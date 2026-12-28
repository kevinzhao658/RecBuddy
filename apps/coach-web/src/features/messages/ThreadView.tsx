import { LIMITS } from '../../lib/limits'
import { Fragment, useEffect, useMemo, useRef, useState } from 'react'
import { useAuth } from '../../auth/AuthProvider'
import { useMessages, useSendMessage, useSendImages, useSendVideo, useMarkThreadRead, useRealtimeThread, useEditMessage, useDeleteMessage, signedChatImageUrl, type StagedVideo } from '../../lib/queries/chat'
import { checkVideo, posterFrame, isVideoFile } from '../../lib/videoFile'
import { fetchConversations, useRenameConversation, useThreadPeople } from '../../lib/queries/conversations'
import { useReactions, useSetReaction } from '../../lib/queries/reactions'
import { summarize } from '../../lib/reactions'
import { blockUser, invalidateAfterBlock } from '../../lib/queries/moderation'
import { MenuIcon } from '../../components/ui/Icon'
import { StagedVideoTile } from './StagedVideoTile'
import { ReportDialog, type ReportTarget } from '../chat/ReportDialog'
import { ConfirmDialog } from '../roster/ConfirmDialog'
import { supabase } from '../../lib/supabase'
import { useQueryClient } from '@tanstack/react-query'
import { conversationSubtitle, conversationTitle } from '../../lib/conversations'
import { copyText, quotePreview } from '../../lib/messageText'
import { copyTextToClipboard, copyImageToClipboard, imageFilesFromClipboard } from '../../lib/clipboard'
import { useUnit } from '../../lib/useUnit'
import type { Conversation, Message, ImageCard, Workout } from '../../lib/types'
import type { MessageAction } from '../chat/MessageMenu'
import { latestCardIds, supersededCardIds } from '../../lib/runcardRollup'
import { MessageItem, type Sender } from '../chat/MessageItem'
import { ArrowLeftIcon } from '../../components/ui/FormIcons'

const initialsOf = (name: string) =>
  name.split(' ').filter(Boolean).slice(0, 2).map((w) => w[0]).join('').toUpperCase() || '·'

// A new "session" header is shown when the chat went quiet for over two hours
// (or it's a new day) — otherwise messages flow without timestamps.
const SESSION_GAP_MS = 2 * 60 * 60 * 1000
// Most photos stageable in the composer at once (matches the iOS picker cap).
const MAX_PHOTOS = 6
/** Kinds whose text (or caption) the sender can edit; cards stay as logged. */
const EDITABLE = new Set(['text', 'image', 'video'])
const sameDay = (a: Date, b: Date) => a.toDateString() === b.toDateString()
function sessionLabel(iso: string): string {
  const d = new Date(iso)
  const time = d.toLocaleTimeString([], { hour: 'numeric', minute: '2-digit' })
  const now = new Date()
  const yest = new Date(now); yest.setDate(now.getDate() - 1)
  if (sameDay(d, now)) return `Today ${time}`
  if (sameDay(d, yest)) return `Yesterday ${time}`
  return `${d.toLocaleDateString([], { month: 'short', day: 'numeric' })} · ${time}`
}

/** One conversation (team or chat): messages, reactions-ready rows, reply,
 *  copy/paste, photos, and the composer. Rendered by the Messages page. */
export function ThreadView({ threadId, conversation, onOpenDay, onInfo, initialWorkout, onGone, onBack }: {
  threadId: string
  /** Inbox row for the header (title, members, read-only). */
  conversation?: Conversation | null
  onOpenDay?: (date: string, workoutId?: string) => void
  onInfo?: () => void
  /** "Message athlete about this" — attach this workout to the composer. */
  initialWorkout?: Pick<Workout, 'id' | 'date' | 'type' | 'title'> | null
  /** This thread is no longer readable (e.g. I blocked my athlete): close it. */
  onGone?: () => void
  /** Phones: back to the inbox (list and thread share the screen below md). */
  onBack?: () => void
}) {
  const { session } = useAuth()
  const meId = session!.user.id
  const messagesQ = useMessages(threadId)
  const send = useSendMessage(threadId)
  const sendImages = useSendImages(threadId)
  const sendVideo = useSendVideo(threadId)
  const fileInputRef = useRef<HTMLInputElement>(null)
  const taRef = useRef<HTMLTextAreaElement>(null)
  const markRead = useMarkThreadRead(threadId)
  useRealtimeThread(threadId)

  const people = useThreadPeople(threadId)
  const reactionsQ = useReactions(threadId)
  const setReaction = useSetReaction(threadId)
  const readOnly = conversation?.read_only ?? false
  const qc = useQueryClient()
  const [reportTarget, setReportTarget] = useState<ReportTarget | null>(null)
  const [blockTarget, setBlockTarget] = useState<ReportTarget | null>(null)
  const [modError, setModError] = useState<string | null>(null)
  // After a block: refresh everything, and close the thread if it's gone for me.
  const afterBlocked = async () => {
    invalidateAfterBlock(qc)
    try {
      const rows = await fetchConversations(supabase)
      if (!rows.some((c) => c.thread_id === threadId)) onGone?.()
    } catch { /* the inbox refetch will catch up */ }
  }
  const doBlock = async (t: ReportTarget) => {
    setBlockTarget(null)
    try {
      await blockUser(supabase, t.userId)
    } catch { setModError(`Couldn't block ${t.userName}. Try again.`); return }
    await afterBlocked()
  }
  const { unit } = useUnit()
  // Replies: the message being answered; a workout attached from the results
  // view; the row flashed after jumping to an original from its quote.
  const [replyingTo, setReplyingTo] = useState<Message | null>(null)
  // Editing one of my messages: the composer holds its text; what I was
  // typing before comes back when the edit is saved or cancelled.
  const [editing, setEditing] = useState<{ m: Message; draft: string } | null>(null)
  const [deleting, setDeleting] = useState<Message | null>(null)
  // Deleted messages collapse right away; the refetch then drops them for good.
  const [leaving, setLeaving] = useState<ReadonlySet<string>>(new Set())
  const editMessage = useEditMessage(threadId)
  const deleteMessage = useDeleteMessage(threadId)
  const [workoutQuote, setWorkoutQuote] = useState(initialWorkout ?? null)
  const [highlightId, setHighlightId] = useState<string | null>(null)

  /** Per-message actions for the press-and-hold menu, in the iOS menu's order and wording. */
  const actionsFor = (m: Message): MessageAction[] => {
    // No Reply where nothing can be sent.
    const out: MessageAction[] = readOnly ? [] : [{ key: 'reply', label: 'Reply', icon: 'reply', onClick: () => startReply(m) }]
    const text = copyText(m, unit)
    if (text) out.push({ key: 'copy', label: 'Copy', icon: 'copy', doneLabel: 'Copied', onClick: () => copyTextToClipboard(text) })
    const img = m.kind === 'image' ? (m.payload as ImageCard | null) : null
    if (img?.path || (img?.url && /^https:\/\//i.test(img.url))) {
      out.push({ key: 'copy-image', label: 'Copy Photo', icon: 'photo', doneLabel: 'Copied', onClick: async () =>
        copyImageToClipboard(img.path ? await signedChatImageUrl(img.path) : img.url!) })
    }
    if (m.from_user_id === meId) {
      if (!readOnly && EDITABLE.has(m.kind)) out.push({ key: 'edit', label: 'Edit', icon: 'edit', onClick: () => startEdit(m) })
      out.push({ key: 'delete', label: 'Delete', icon: 'trash', destructive: true, separated: true, onClick: () => setDeleting(m) })
    }
    if (m.from_user_id !== meId) {
      const name = senders[m.from_user_id]?.name ?? 'this person'
      out.push({ key: 'report', label: 'Report message', icon: 'report', separated: true, onClick: () => setReportTarget({ userId: m.from_user_id, userName: name, messageId: m.id }) })
      out.push({ key: 'block', label: `Block ${name}`, icon: 'block', destructive: true, onClick: () => setBlockTarget({ userId: m.from_user_id, userName: name }) })
    }
    return out
  }
  const [text, setText] = useState('')
  const [sendError, setSendError] = useState<string | null>(null)
  // Picked photos are STAGED here (with previews) so a caption can be added
  // before sending — nothing uploads until Send. Capped at MAX_PHOTOS.
  const [staged, setStaged] = useState<File[]>([])
  // One video per message; it sends after any staged photos and carries the caption.
  const [stagedVideo, setStagedVideo] = useState<StagedVideo | null>(null)
  const [preparingVideo, setPreparingVideo] = useState(false)
  const stagedUrls = useMemo(() => staged.map((f) => URL.createObjectURL(f)), [staged])
  useEffect(() => () => { stagedUrls.forEach((u) => URL.revokeObjectURL(u)) }, [stagedUrls])
  const scrollRef = useRef<HTMLDivElement>(null)
  const messages = messagesQ.data ?? []
  // Re-shared cards for the same workout roll up into a placeholder that
  // jumps to the newest card.
  const superseded = useMemo(() => supersededCardIds(messages), [messages])
  const latestCards = useMemo(() => latestCardIds(messages), [messages])
  const jumpToMessage = (id: string) =>
    document.getElementById(`msg-${id}`)?.scrollIntoView?.({ behavior: 'smooth', block: 'center' })
  const byId = useMemo(() => new Map((messagesQ.data ?? []).map((m) => [m.id, m])), [messagesQ.data])

  // Resolve each from_user_id → name/initials: every coach on the team + the athlete.
  const senders: Record<string, Sender> = {}
  for (const p of people.data ?? []) senders[p.user_id] = { name: p.name, initials: p.initials || initialsOf(p.name), avatarUrl: p.avatar_url }
  const title = conversation ? conversationTitle(conversation) : 'Conversation'
  // Groups and team chats can be named: double-click the names in the header.
  const renamable = !!conversation && !readOnly && (conversation.kind === 'team' || conversation.members.length >= 2)
  const rename = useRenameConversation()
  const [naming, setNaming] = useState<string | null>(null)
  const saveName = () => {
    if (naming === null) return
    const next = naming.trim()
    setNaming(null)
    if (next === (conversation?.title ?? '')) return
    rename.mutate({ threadId, title: next }, { onError: () => setModError("Couldn't rename the chat. Try again.") })
  }
  const subtitle = conversation ? conversationSubtitle(conversation) : ''

  // Mark the athlete's unread messages read once the thread opens.
  useEffect(() => { if (threadId) markRead.mutate() }, [threadId]) // eslint-disable-line react-hooks/exhaustive-deps
  // Keep the latest message in view.
  useEffect(() => { scrollRef.current?.scrollTo?.({ top: scrollRef.current.scrollHeight }) }, [messages.length])
  // Auto-grow the composer with line breaks, up to ~7rem (max-h-28), then scroll.
  useEffect(() => {
    const el = taRef.current
    if (!el) return
    el.style.height = 'auto'
    el.style.height = `${Math.min(el.scrollHeight, 112)}px`
  }, [text])

  function startReply(m: Message) {
    setReplyingTo(m)
    taRef.current?.focus()
  }
  function startEdit(m: Message) {
    setEditing((e) => ({ m, draft: e ? e.draft : text }))
    setText(m.body ?? '')
    setReplyingTo(null)
    taRef.current?.focus()
  }
  function endEdit() {
    setText(editing?.draft ?? '')
    setEditing(null)
  }
  const authorOf = (m: Message) => m.from_user_id === meId ? 'You' : senders[m.from_user_id]?.name ?? 'Coach'
  const quoteFor = (m: Message) => {
    if (!m.reply_to_id) return undefined
    const original = byId.get(m.reply_to_id)
    if (!original) return { author: '', text: '', available: false }
    return {
      author: authorOf(original), text: quotePreview(original), available: true,
      onClick: () => {
        jumpToMessage(original.id)
        setHighlightId(original.id)
        setTimeout(() => setHighlightId((h) => (h === original.id ? null : h)), 1200)
      },
    }
  }

  // A rejected send puts the draft back and says why, instead of losing it.
  const failed = (restore: () => void) => (e: Error) => {
    restore()
    setSendError(/isn.t allowed/.test(e.message)
      ? "That message includes language that isn't allowed."
      : "Couldn't send your message. Try again.")
  }
  /** Pasted, dropped or picked files: photos stage as before; a video is checked
   *  against the limits and gets a poster frame first. */
  const addFiles = async (files: File[]) => {
    const images = files.filter((f) => f.type.startsWith('image/'))
    if (!images.length && !files.some(isVideoFile)) {
      setSendError('You can attach photos, or an MP4 or MOV video.')
      return
    }
    if (images.length) setStaged((prev) => [...prev, ...images].slice(0, MAX_PHOTOS))
    const video = files.find(isVideoFile)
    if (!video) return
    setSendError(null)
    setPreparingVideo(true)
    try {
      const check = await checkVideo(video)
      if (!check.ok) { setSendError(check.error); return }
      const poster = await posterFrame(video)
      setStagedVideo({ file: video, duration: check.duration, w: check.w, h: check.h, poster: poster?.blob ?? null })
    } finally {
      setPreparingVideo(false)
    }
  }

  // Drag a file anywhere in the window while a chat is open: the chat shows
  // where it'll land, and a drop anywhere attaches to it (never navigates away).
  const [dragging, setDragging] = useState(false)
  const addFilesRef = useRef(addFiles)
  useEffect(() => { addFilesRef.current = addFiles })
  useEffect(() => {
    if (readOnly) return
    let depth = 0
    const hasFiles = (e: DragEvent) => !!e.dataTransfer?.types?.includes('Files')
    const enter = (e: DragEvent) => { if (hasFiles(e)) { depth++; setDragging(true) } }
    const leave = (e: DragEvent) => { if (hasFiles(e) && --depth <= 0) { depth = 0; setDragging(false) } }
    const over = (e: DragEvent) => { if (hasFiles(e)) e.preventDefault() }
    const drop = (e: DragEvent) => {
      if (!hasFiles(e)) return
      e.preventDefault()
      depth = 0; setDragging(false)
      const files = Array.from(e.dataTransfer?.files ?? [])
      if (files.length) void addFilesRef.current(files)
    }
    window.addEventListener('dragenter', enter); window.addEventListener('dragleave', leave)
    window.addEventListener('dragover', over); window.addEventListener('drop', drop)
    return () => {
      window.removeEventListener('dragenter', enter); window.removeEventListener('dragleave', leave)
      window.removeEventListener('dragover', over); window.removeEventListener('drop', drop)
    }
  }, [readOnly])

  const submit = () => {
    const body = text.trim()
    if (!threadId) return
    if (editing) {
      const { m } = editing
      if (m.kind === 'text' && !body) return
      endEdit()
      if (body !== (m.body ?? '')) {
        editMessage.mutate({ id: m.id, body }, { onError: failed(() => { setEditing({ m, draft: '' }); setText(text) }) })
      }
      return
    }
    const reply = replyingTo
    setSendError(null)
    if (stagedVideo) {
      const video = stagedVideo, files = staged
      setStagedVideo(null); setStaged([]); setText(''); setReplyingTo(null)
      const restore = () => { setStagedVideo(video); setText(text); setReplyingTo(reply) }
      const sendTheVideo = () => sendVideo.mutate(
        { video, body: body || undefined, replyToId: files.length ? null : reply?.id ?? null },
        { onError: () => { restore(); setSendError("Couldn't send that video — try again.") } })
      if (!files.length) return sendTheVideo()
      // Photos first (the reply rides on the first), then the captioned video.
      sendImages.mutate({ files, replyToId: reply?.id ?? null },
        { onSuccess: sendTheVideo, onError: failed(() => { setStaged(files); restore() }) })
      return
    }
    if (staged.length) {
      const files = staged
      setStaged([])
      setText('')
      setReplyingTo(null)
      sendImages.mutate({ files, body: body || undefined, replyToId: reply?.id ?? null },
        { onError: failed(() => { setStaged(files); setText(text); setReplyingTo(reply) }) })
      return
    }
    if (!body) return
    const workout = workoutQuote
    setText('')
    setReplyingTo(null)
    setWorkoutQuote(null)
    send.mutate({ body, replyToId: reply?.id ?? null, workout },
      { onError: failed(() => { setText(text); setReplyingTo(reply); setWorkoutQuote(workout) }) })
  }

  return (
    <section className="relative flex h-full min-h-0 min-w-0 flex-1 flex-col">
        {dragging && (
          <div aria-hidden className="pointer-events-none absolute inset-0 z-40 p-3 motion-safe:animate-rb-fade">
            <div className="rb-glass grid h-full place-items-center rounded-[18px] border-2 border-dashed border-accent/60">
              <div className="text-center">
                <span className="mx-auto mb-3 grid h-12 w-12 place-items-center rounded-full bg-accent/15 text-accent">
                  <MenuIcon name="photo" className="h-6 w-6" />
                </span>
                <p className="font-display text-[22px] font-bold leading-tight text-text">Drop to attach</p>
                <p className="mt-1 text-sm text-text-mute">Photos, or one video up to 60 seconds</p>
              </div>
            </div>
          </div>
        )}
        <header className="flex items-center justify-between gap-2 border-b border-line px-4 py-3">
          {onBack && (
            <button aria-label="Back to messages" onClick={onBack}
              className="grid h-8 w-8 shrink-0 place-items-center rounded-full text-text-mute hover:text-text md:hidden">
              <ArrowLeftIcon />
            </button>
          )}
          <div className="min-w-0 flex-1">
            {naming !== null ? (
              <input aria-label="Chat name" maxLength={LIMITS.chatName} autoFocus value={naming} placeholder={title}
                onChange={(e) => setNaming(e.target.value)} onBlur={saveName}
                onKeyDown={(e) => {
                  if (e.key === 'Enter') { e.preventDefault(); saveName() }
                  if (e.key === 'Escape') setNaming(null)
                }}
                className="w-full rounded-[8px] border border-line bg-surface2 px-2 py-0.5 font-display text-lg font-bold leading-tight text-text outline-none placeholder:text-text-faint" />
            ) : (
              <h2 onDoubleClick={renamable ? () => setNaming(conversation?.title ?? '') : undefined}
                title={renamable ? 'Double-click to rename' : undefined}
                className={`truncate font-display text-lg font-bold leading-tight ${renamable ? 'cursor-text' : ''}`}>{title}</h2>
            )}
            <p className="text-[11px] font-semibold text-accent">{subtitle}</p>
          </div>
          {onInfo && (
            <button aria-label="Conversation info" onClick={onInfo}
              className="grid h-8 w-8 place-items-center rounded-full border border-line text-sm text-text-mute hover:text-text">i</button>
          )}
        </header>

        <div ref={scrollRef} data-testid="thread-scroll" className="flex flex-1 flex-col overflow-y-auto p-4">
          {/* Fills the space above a short thread, so messages sit at the bottom
              and older ones slide down when a newer one is deleted. */}
          {messages.length > 0 && <div aria-hidden className="mt-auto" />}
          {messagesQ.isLoading && <p className="text-sm text-text-faint">Loading…</p>}
          {!messagesQ.isLoading && messages.length === 0 && (
            <p className="m-auto max-w-[80%] text-center text-sm text-text-faint">No messages yet. Say hello.</p>
          )}
          {messages.map((m, i) => {
            // A separator (new session) breaks the flow at a > 1h gap or a new day.
            const sepBefore = (idx: number) => {
              if (idx === 0) return true
              const gap = new Date(messages[idx].created_at).getTime() - new Date(messages[idx - 1].created_at).getTime()
              return gap > SESSION_GAP_MS || !sameDay(new Date(messages[idx].created_at), new Date(messages[idx - 1].created_at))
            }
            // A block starts on a sender change or after a separator.
            const newBlock = (idx: number) => idx === 0 || messages[idx - 1].from_user_id !== messages[idx].from_user_id || sepBefore(idx)
            const sep = sepBefore(i)
            const startsBlock = newBlock(i)
            const showAvatar = i === messages.length - 1 || newBlock(i + 1)
            const gone = leaving.has(m.id)
            return (
              <Fragment key={m.id}>
                {sep && <div className="my-3 text-center text-[11px] text-text-faint">{sessionLabel(m.created_at)}</div>}
                <div data-testid="message-slot" data-leaving={gone || undefined} aria-hidden={gone || undefined}
                  className={`grid transition-[grid-template-rows,opacity] duration-200 ease-out motion-reduce:transition-none
                    ${gone ? 'grid-rows-[0fr] opacity-0' : 'grid-rows-[1fr]'}`}>
                <div className={gone ? 'min-h-0 overflow-hidden' : 'min-h-0'}>
                <MessageItem m={m} mine={m.from_user_id === meId} domId={`msg-${m.id}`}
                  sender={senders[m.from_user_id] ?? { name: 'Coach', initials: '·' }}
                  showName={startsBlock} showAvatar={showAvatar} grouped={!startsBlock}
                  superseded={superseded.has(m.id)}
                  onJumpToLatest={m.workout_id && latestCards.has(`${m.kind}:${m.workout_id}`)
                    ? () => jumpToMessage(latestCards.get(`${m.kind}:${m.workout_id}`)!)
                    : undefined}
                  onOpenWorkout={onOpenDay} actions={actionsFor(m)}
                  quote={quoteFor(m)} highlighted={highlightId === m.id}
                  reactions={summarize(reactionsQ.data ?? [], m.id, meId, (uid) => (uid === meId ? 'You' : senders[uid]?.name ?? 'Someone'))}
                  onReact={readOnly ? undefined : (kind) => setReaction.mutate({ messageId: m.id, kind })} />
                </div>
                </div>
              </Fragment>
            )
          })}
        </div>

        {readOnly ? (
          <p className="border-t border-line px-4 py-4 text-center text-sm text-text-mute">This conversation is read-only.</p>
        ) : (<>
        {/* Reply / workout context — shown above the composer until sent or cleared */}
        {(replyingTo || workoutQuote || editing) && (
          <div className="space-y-2 border-t border-line px-3 pt-3">
            {editing && (
              <ComposerContext title="Editing message" detail={quotePreview(editing.m)}
                clearLabel="Cancel edit" onClear={endEdit} />
            )}
            {replyingTo && (
              <ComposerContext title={`Replying to ${authorOf(replyingTo)}`} detail={quotePreview(replyingTo)}
                clearLabel="Cancel reply" onClear={() => setReplyingTo(null)} />
            )}
            {workoutQuote && (
              <ComposerContext title="About a workout" detail={workoutQuote.title}
                clearLabel="Remove workout" onClear={() => setWorkoutQuote(null)} />
            )}
          </div>
        )}

        {/* Staged attachment previews — shown above the composer until sent/removed */}
        {(staged.length > 0 || stagedVideo || preparingVideo) && (
          <div className="border-t border-line px-3 pt-3">
            <div className="flex items-end gap-3 overflow-x-auto pb-1 pt-2">
              {stagedUrls.map((url, i) => (
                <div key={url} className="relative shrink-0">
                  <img src={url} alt={`Attached photo ${i + 1}`} className="h-16 w-16 rounded-[10px] object-cover" />
                  <button aria-label={`Remove attachment ${i + 1}`}
                    onClick={() => setStaged((prev) => prev.filter((_, j) => j !== i))}
                    className="absolute -right-2 -top-2 grid h-5 w-5 place-items-center rounded-full bg-surface2 text-xs text-text ring-1 ring-line hover:text-missed">✕</button>
                </div>
              ))}
              {preparingVideo && <span className="text-xs text-text-faint">Preparing…</span>}
              {stagedVideo && <StagedVideoTile video={stagedVideo} onRemove={() => setStagedVideo(null)} />}
            </div>
            <p className="mt-1 text-xs text-text-faint">
              {[staged.length === 1 ? 'Photo attached' : staged.length ? `${staged.length} photos attached` : null,
                stagedVideo ? 'Video attached' : null].filter(Boolean).join(' · ')} — add a caption below, then Send.
            </p>
          </div>
        )}

        <div className="flex items-end gap-2 border-t border-line p-3">
          <input
            ref={fileInputRef}
            type="file"
            accept="image/*,video/mp4,video/quicktime"
            multiple
            className="hidden"
            onChange={(e) => {
              const files = Array.from(e.target.files ?? [])
              if (files.length) void addFiles(files)
              e.target.value = ''
            }}
          />
          <button
            aria-label="Attach photos or a video"
            onClick={() => fileInputRef.current?.click()}
            disabled={!!editing || sendImages.isPending || staged.length >= MAX_PHOTOS}
            className="shrink-0 text-text-faint hover:text-text-mute disabled:opacity-50"
          >
            <svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="currentColor" width={20} height={20} aria-hidden="true">
              <path d="M21 19V5a2 2 0 00-2-2H5a2 2 0 00-2 2v14a2 2 0 002 2h14a2 2 0 002-2zM8.5 13.5l2.5 3.01L14.5 12l4.5 6H5l3.5-4.5z"/>
            </svg>
          </button>
          <textarea ref={taRef} aria-label="Message" maxLength={LIMITS.message} value={text} rows={1} autoFocus={!!initialWorkout}
            placeholder={staged.length ? 'Add a caption…' : 'Message…'}
            onChange={(e) => setText(e.target.value)}
            onPaste={(e) => {
              // Pasted screenshots, photos and videos stage as attachments; text pastes normally.
              const files = [...imageFilesFromClipboard(e.clipboardData),
                ...Array.from(e.clipboardData?.files ?? []).filter(isVideoFile)]
              if (!files.length) return
              e.preventDefault()
              void addFiles(files)
            }}
            onKeyDown={(e) => {
              if (e.key === 'Enter' && !e.shiftKey) { e.preventDefault(); submit() }
              if (e.key === 'Escape' && editing) endEdit()
            }}
            className="max-h-28 flex-1 resize-none overflow-y-auto rounded-[12px] border border-line bg-surface2 px-3 py-2 text-sm text-text placeholder:text-text-faint focus:border-text-mute focus:outline-none" />
          <button aria-label={editing ? 'Save edit' : 'Send message'} onClick={submit}
            disabled={editing ? editing.m.kind === 'text' && !text.trim()
              : (!text.trim() && !staged.length && !stagedVideo) || preparingVideo || send.isPending || sendImages.isPending || sendVideo.isPending}
            className="rb-glow rounded-[12px] bg-accent px-4 py-2 text-sm font-semibold text-on-accent disabled:opacity-50">{editing ? 'Save' : 'Send'}</button>
        </div>
        {sendError && <p role="alert" className="px-4 pb-2 text-xs text-missed">{sendError}</p>}
        </>)}
        {modError && <p className="px-4 pb-2 text-xs text-missed">{modError}</p>}
        {reportTarget && <ReportDialog open target={reportTarget} onClose={() => setReportTarget(null)}
          onDone={(blocked) => { if (blocked) afterBlocked() }} />}
        <ConfirmDialog open={!!deleting} confirmLabel="Delete" danger icon="trash"
          title="Delete this message?" detail="It's removed for everyone in this conversation."
          onCancel={() => setDeleting(null)}
          onConfirm={() => {
            const m = deleting!
            setDeleting(null)
            if (editing?.m.id === m.id) endEdit()
            if (replyingTo?.id === m.id) setReplyingTo(null)
            const back = () => setLeaving((s) => { const n = new Set(s); n.delete(m.id); return n })
            setLeaving((s) => new Set(s).add(m.id))
            // Delete after the 200 ms collapse, so the refetch can't cut it short.
            setTimeout(() => deleteMessage.mutate(m.id, {
              onError: () => { back(); setModError("Couldn't delete that message. Try again.") },
            }), 200)
          }} />
        <ConfirmDialog open={!!blockTarget} confirmLabel="Block" danger icon="block"
          title={blockTarget ? `Block ${blockTarget.userName}?` : ''}
          detail="They can't message you or add you to chats, and their messages are hidden from you."
          onCancel={() => setBlockTarget(null)} onConfirm={() => blockTarget && doBlock(blockTarget)} />
    </section>
  )
}

/** "Replying to …" / "About a workout" bar above the composer. */
function ComposerContext({ title, detail, clearLabel, onClear }: { title: string; detail: string; clearLabel: string; onClear: () => void }) {
  return (
    <div className="flex items-center gap-2.5">
      <span className="w-[3px] self-stretch rounded-full bg-accent" aria-hidden />
      <div className="min-w-0 flex-1">
        <p className="text-xs font-bold text-accent">{title}</p>
        <p className="truncate text-xs text-text-mute">{detail}</p>
      </div>
      <button aria-label={clearLabel} onClick={onClear}
        className="grid h-5 w-5 shrink-0 place-items-center rounded-full bg-surface2 text-xs text-text ring-1 ring-line hover:text-missed">✕</button>
    </div>
  )
}
