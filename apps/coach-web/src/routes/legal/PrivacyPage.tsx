import { LegalPage, LegalSection } from './LegalPage'

const EMAIL = <a href="mailto:support@recbuddy.app" className="font-semibold text-accent hover:brightness-110">support@recbuddy.app</a>

export default function PrivacyPage() {
  return (
    <LegalPage title="Privacy Policy" updated="December 29, 2026">
      <p>
        RecBuddy (&ldquo;RecBuddy,&rdquo; &ldquo;we,&rdquo; &ldquo;us,&rdquo; or &ldquo;our&rdquo;) provides a
        running-training app that connects athletes with their coaches. This Privacy Policy explains
        what we collect, how we use it, and the choices you have. It applies to the RecBuddy iOS app
        and related services.
      </p>
      <p>If you do not agree with this policy, please do not use RecBuddy.</p>

      <LegalSection title="Who we are">
        <p>RecBuddy is operated by an individual developer. For any privacy question or request, contact us at {EMAIL}.</p>
      </LegalSection>

      <LegalSection title="Information we collect">
        <p>We only collect information needed to run the coaching experience. We do <strong>not</strong> use third-party analytics, advertising, or tracking SDKs, and we do <strong>not</strong> sell your data.</p>
        <p><strong>Account information</strong></p>
        <ul>
          <li>Email address</li>
          <li>Name and initials</li>
          <li>Optional profile details you choose to add (avatar image)</li>
          <li>Account role (athlete or coach)</li>
        </ul>
        <p><strong>Sign in with Apple or Google</strong></p>
        <ul>
          <li>If you sign in with Apple or Google, that provider shares your name, email address, and an account identifier with us. We use them only to create and sign you in to your RecBuddy account. We don&rsquo;t receive your Apple or Google password.</li>
          <li>With Apple&rsquo;s &ldquo;Hide My Email,&rdquo; we receive a private relay address that forwards to your inbox, not your real email address.</li>
          <li>You can connect or disconnect Apple and Google from Settings. Any connected method signs you in to the same account.</li>
        </ul>
        <p><strong>Training profile</strong></p>
        <ul>
          <li>Experience level and primary running goal</li>
          <li>If you coach, what you coach (such as running or strength), your organization, website, and bio if you add them, whether athletes can find you, and your coach settings, such as your celebration emojis and whether athletes can change workouts you planned</li>
        </ul>
        <p><strong>Training and fitness data</strong></p>
        <ul>
          <li>Training plans and goals (goal race, distance, target time and pace, dates)</li>
          <li>Scheduled workouts and workout details, including workouts you add yourself, and who added each one</li>
          <li>Workouts you log, including distance, pace, time, and optionally <strong>heart rate</strong> and a perceived-effort (&ldquo;feel&rdquo;) rating, plus any notes you add. You can enter this manually, or let RecBuddy import it from Apple Health (see below).</li>
        </ul>
        <p><strong>Communications</strong></p>
        <ul>
          <li>Messages, photos, videos, workout cards, reactions, and replies in your conversations: your team chat, 1:1 chats, and group chats</li>
          <li>Emojis that coaches send to celebrate completed workouts</li>
          <li>Coach–athlete connections you create using invite codes or requests, and requests that are still waiting for an answer</li>
          <li>Photos, videos and images you choose to share in chat</li>
        </ul>
        <p><strong>Safety and moderation</strong></p>
        <ul>
          <li>Reports you submit about a message or user: the reason, any details you add, and a copy of the reported message</li>
          <li>Users you block</li>
          <li>The date you accepted our Terms &amp; Conditions</li>
        </ul>
        <p><strong>Technical information</strong></p>
        <ul>
          <li>Standard information needed to operate the app securely, such as authentication tokens and timestamps. We do not maintain advertising identifiers or a behavioral tracking profile.</li>
        </ul>
      </LegalSection>

      <LegalSection title="Apple Health (HealthKit)">
        <p>With your explicit permission, RecBuddy reads the following from Apple Health to automatically log your completed workouts against your training plan:</p>
        <ul>
          <li>Workouts (your recorded runs and rides)</li>
          <li>Running and cycling distance</li>
          <li>Heart rate</li>
        </ul>
        <p>Access is <strong>read-only</strong> — RecBuddy never writes to or modifies your Apple Health data. You grant this access through Apple&rsquo;s standard Health permission prompt, and you can review or revoke it at any time in the Apple Health app or iOS Settings.</p>
        <p>When RecBuddy matches a Health workout to a planned workout, the resulting logged run (distance, pace, time, heart rate) is stored in our backend and shown to your connected coach as a completed workout — this is the purpose of the feature.</p>
        <p>We use Apple Health data <strong>only</strong> to provide this in-app functionality. We never use it for advertising or marketing, never sell it, and never share it with third parties for their own purposes. It is not shared with any third party other than our backend service provider (Supabase) acting on our behalf.</p>
      </LegalSection>

      <LegalSection title="How we use your information">
        <ul>
          <li>Provide core features: build and display your plan, log workouts, and enable athlete–coach messaging and plan adjustments</li>
          <li>Authenticate you and keep your account secure</li>
          <li>Send transactional emails you request or that are required for your account, such as email confirmation and password reset</li>
          <li>Respond to your support requests</li>
          <li>Keep RecBuddy safe: review reports, enforce our Terms, block messages that contain prohibited language, and honor blocks between users</li>
          <li>Maintain, debug, and improve the service</li>
          <li>Comply with legal obligations</li>
        </ul>
        <p>We do not use your information for advertising, and we do not sell or rent it.</p>
      </LegalSection>

      <LegalSection title="How your information is shared">
        <ul>
          <li><strong>With your coach or athlete.</strong> RecBuddy is a two-sided coaching tool. When you connect with a coach (or an athlete connects with you), training data and messages relevant to that relationship are visible to the connected person. This is the core purpose of the app. Your coaches can see the workouts you add, but a coach can&rsquo;t change them unless you allow it in Settings. Coaches with Edit or Admin access can change workouts that any of your coaches planned. You and your head coach can change each coach&rsquo;s access, and you can remove any coach at any time. You and your coaches can all see the emojis sent on your completed workouts. A coach can ask to coach you, or to join a team as a co-coach, but nothing is shared until you accept. Reports are private: we never tell the reported user who reported them. A user you block can no longer message you directly or see your private conversations with them; in a group chat you both belong to, you stop seeing their messages, but they can still see what you post there unless you leave the group.</li>
          <li><strong>In Find coaches.</strong> If you coach and turn on &ldquo;Let athletes find me,&rdquo; anyone signed in to RecBuddy can search for your name or organization and see your name, photo, organization, website, bio, and what you coach. When an athlete asks you to coach them, you see their name and photo. You see their training only if you accept.</li>
          <li><strong>With people in your conversations.</strong> Everyone in a conversation sees each other&rsquo;s names, photos, messages, and reactions. A conversation is visible only to its members. Athletes who share a coach can find each other by name to start a chat, unless you turn that off in Settings. When a coach is removed from your team, they leave your group chats that include you, and your 1:1 with them becomes read-only.</li>
          <li><strong>Service providers.</strong> We use Supabase as our hosting and backend provider to store data and handle authentication and email delivery on our behalf, and Resend to deliver safety-report notifications to our support team (these include the reported content and the names and emails of the users involved). They process data only to provide these services to us.</li>
          <li><strong>Human check.</strong> When you sign up as a coach on our website, Cloudflare Turnstile checks that you&rsquo;re a person. Cloudflare receives technical information, such as your IP address and browser details, to do this.</li>
          <li><strong>Sign-in providers.</strong> If you choose to sign in with Apple or Google, the provider confirms your identity to us. Their own privacy policies cover what they do with that sign-in.</li>
          <li><strong>Legal reasons.</strong> We may disclose information if required by law or to protect the rights, safety, or security of users or the public.</li>
          <li><strong>Business transfers.</strong> If ownership of RecBuddy changes, information may be transferred as part of that transaction, subject to this policy.</li>
        </ul>
        <p>We do not otherwise share your personal information with third parties.</p>
      </LegalSection>

      <LegalSection title="Data retention">
        <p>We keep your information for as long as your account is active or as needed to provide the service. Videos you send in chat are deleted from our servers about 7 days after they&rsquo;re sent, or later only while a report about them is under review. A still preview image of each video is kept with the conversation. Copies already saved on a participant&rsquo;s device stay on that device under their control. You can edit or delete messages you&rsquo;ve sent. A deleted message is removed for everyone in the conversation, and its photo or video is deleted from our servers within about a day, or later only while a report about it is under review. When you delete your account (see below), we delete your personal data, except where we are required to retain limited information for legal or security reasons. If a coach deletes their account, the workouts they planned stay in your plan, but no longer show who planned them. Emojis they sent are deleted. Reports about abusive content are kept after either account is deleted, so we can act on them and protect other users.</p>
      </LegalSection>

      <LegalSection title="Your choices and rights">
        <ul>
          <li><strong>Access and update.</strong> You can view and edit your profile in the app.</li>
          <li><strong>Delete your account.</strong> RecBuddy includes in-app account deletion (Settings → Account → Delete account). Deleting your account permanently removes your personal data from our systems. This action cannot be undone. If you signed in with Apple, we also revoke RecBuddy&rsquo;s access to your Apple sign-in.</li>
          <li><strong>Disconnect a coach.</strong> You can remove a coach connection in the app at any time.</li>
          <li><strong>Who can find you.</strong> Turn off &ldquo;Let my coach&rsquo;s other athletes find me&rdquo; in Settings to keep other athletes from starting chats with you. You can also leave any group chat. If you coach, turn off &ldquo;Let athletes find me&rdquo; in Settings to stay out of Find coaches.</li>
          <li><strong>Report and block.</strong> You can report any message or user and block any user from the app; unblock anytime in Settings (Settings → Privacy in the iPhone app, Settings → Blocked on the web).</li>
          <li><strong>Regional rights.</strong> Depending on where you live, you may have additional rights (such as access, correction, deletion, or portability). Contact us at the email above to exercise them.</li>
        </ul>
      </LegalSection>

      <LegalSection title="Data security">
        <p>We use industry-standard measures, including encryption in transit (HTTPS), to protect your information. No method of transmission or storage is completely secure, so we cannot guarantee absolute security.</p>
      </LegalSection>

      <LegalSection title="Children&rsquo;s privacy">
        <p>RecBuddy is not directed to children under 13, and we do not knowingly collect personal information from them. If you believe a child has provided us personal information, contact us and we will delete it.</p>
      </LegalSection>

      <LegalSection title="International users">
        <p>Your information may be processed and stored in countries other than your own, including the United States, where data-protection laws may differ. By using RecBuddy, you consent to this processing.</p>
      </LegalSection>

      <LegalSection title="Changes to this policy">
        <p>We may update this policy from time to time. When we do, we will revise the &ldquo;Last updated&rdquo; date above and, where appropriate, provide additional notice. Continued use of RecBuddy after changes take effect means you accept the revised policy.</p>
      </LegalSection>

      <LegalSection title="Contact us">
        <p>Questions or requests? Email {EMAIL}.</p>
      </LegalSection>
    </LegalPage>
  )
}
