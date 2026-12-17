import "../../components/rhythm-base/rhythm.css";
import "./LandingScreen.css";
import { Toast } from "../../components/toast/Toast.js";

// The landing page: what signed-out visitors see at `/`, and the privacy notice at `/privacy`.
// Designed with Didi on the landing canvas (https://claude.ai/artifact/NorCKvKqBLXry4REp1rzEy).
// Ankr is a routine anchor; meals are the first anchor. Every privacy line follows
// docs/privacy/data-map.yml and docs/privacy/subprocessors.yml: change them together.
//
// Motion is CSS only (LandingScreen.css): a load-in for the hero, the anchor's drop and swing, a
// ticker, and scroll-driven reveals where the browser supports them. Reduced motion turns it off.

export type LandingScreenProps = {
  /** Where "Sign in" goes. */
  signInHref?: string;
  /** Shown in the privacy section when set: where to write with privacy questions. */
  contactEmail?: string;
  /** Android only, app not installed: a toast offering the Android app (ADR 0021). */
  androidApp?: { href: string; onDismiss: () => void };
};

/** When the privacy section last changed. */
export const PRIVACY_UPDATED = "15 December 2026";

const TICKER = [
  "Hold fast",
  "Stay on course",
  "Find your rhythm",
  "Steady days",
  "Drop anchor",
];

const STEPS = [
  {
    n: "01",
    title: "Drop anchor",
    body: "Opens straight to the camera. One tap marks the moment. Add a word or two if you like, or don’t.",
  },
  {
    n: "02",
    title: "Hold course",
    body: "Today is one steady line: the anchors you’ve set, the stretch between them, and a gentle hint of when the next one fits.",
  },
  {
    n: "03",
    title: "Read the tides",
    body: "Look back across days and notice the patterns. Long drifts, late evenings, calm weeks.",
  },
];

const STATEMENT =
  "When the day drifts, the anchor holds. No scores and no streaks to break. Plans bend around your day, and a missed anchor only moves the next one.";

const ANCHORS = [
  {
    when: "Now",
    name: "Meals",
    body: "Photo-log meals and snacks and see the spacing of your day.",
    tone: "accent",
  },
  {
    when: "Next",
    name: "Sleep",
    body: "Mark when the day ends, so mornings start from solid ground.",
    tone: "ink",
  },
  {
    when: "Later",
    name: "Movement",
    body: "Fold walks and workouts into the same steady line.",
    tone: "surface",
  },
];

const KEPT = [
  {
    what: "Your photos",
    detail:
      "Stored privately. Location and camera details are stripped on your phone before upload, and again on the server.",
    why: "they are the log.",
  },
  {
    what: "Times and notes",
    detail:
      "When each entry was taken, your time zone, which days you closed, and anything you typed.",
    why: "to draw your days.",
  },
  {
    what: "Your account",
    detail:
      "Your email, Google account ID, name and profile photo link, plus a passkey’s public key so your fingerprint or face unlocks it next time.",
    why: "so only you get in.",
  },
  {
    what: "A few settings",
    detail: "Your time zone, when your day ends, and how and when you want nudges.",
    why: "so days split and reminders come where you expect.",
  },
];

const FACTS = [
  {
    h: "Where it lives",
    p: "On Cloudflare (servers, database, photo storage), which may process data outside Canada. Google only confirms who you are at sign-in, and your profile photo loads from Google; Ankr keeps no Google tokens. Whoever runs this Ankr can reach the stored data through Cloudflare; nobody else can.",
  },
  {
    h: "Take it with you",
    p: "Settings › Account › Export gives a zip of every entry and photo. Settings › Account › Delete account removes everything, photos included. Database backups age out within 30 days.",
  },
  {
    h: "How long",
    p: "Entries and photos stay until you delete them. Sign-in sessions end after 30 days unused and are cleaned up automatically.",
  },
];

function AnchorMark({ className }: { className?: string }) {
  return (
    <svg
      className={className}
      viewBox="0 0 24 24"
      fill="none"
      stroke="currentColor"
      strokeLinecap="round"
      strokeLinejoin="round"
      aria-hidden="true"
    >
      <circle cx="12" cy="5" r="3" />
      <path d="M12 22V8" />
      <path d="M8 11h8" />
      <path d="M5 12H2a10 10 0 0 0 20 0h-3" />
    </svg>
  );
}

function PhoneCard() {
  const meals = [
    { time: "9:30 AM", name: "Breakfast", gap: "Held 3 h 10 min" },
    { time: "12:40 PM", name: "Lunch", gap: "Set 2 h ago" },
  ];
  return (
    <div className="r-land-phone" aria-hidden="true">
      <div className="r-land-phone-card">
        <div className="r-land-phone-head">
          <span>Today’s anchors</span>
          <small>Tue 15 Dec</small>
        </div>
        {meals.map((m) => (
          <div className="r-land-meal" key={m.time}>
            <div className="r-land-rail">
              <span />
              <i />
            </div>
            <div className="r-land-meal-body">
              <div className="r-land-meal-top">
                <strong>{m.time}</strong>
                <span>{m.name}</span>
              </div>
              <div className="r-land-stack">
                <span className="back" />
                <span className="mid" />
                <span className="front">
                  <i />
                </span>
              </div>
              <div className="r-land-meal-gap">{m.gap}</div>
            </div>
          </div>
        ))}
        <div className="r-land-next">
          <span>Next anchor in</span>
          <strong>1:28</strong>
        </div>
      </div>
    </div>
  );
}

export function LandingScreen({
  signInHref = "/signin/",
  contactEmail,
  androidApp,
}: LandingScreenProps) {
  const words = STATEMENT.split(" ");
  return (
    <div className="r-land">
      <header className="r-land-header">
        <div className="r-land-wrap r-land-header-row">
          <a className="r-land-brand" href="/">
            <span className="r-land-logo">
              <AnchorMark />
            </span>
            Ankr
          </a>
          <nav className="r-land-nav" aria-label="Page">
            <a href="#how">How it works</a>
            <a href="#privacy">Privacy</a>
            <a className="r-land-btn r-land-btn--ink" href={signInHref}>
              Sign in
            </a>
          </nav>
        </div>
      </header>

      <main>
        <section className="r-land-wrap r-land-hero">
          <div className="r-land-glow r-land-sv r-land-sv-grow" aria-hidden="true" />
          <div className="r-land-drop" aria-hidden="true">
            <div className="r-land-swing">
              <span className="r-land-rope" />
              <AnchorMark className="r-land-anchor" />
            </div>
          </div>
          <div className="r-land-hero-copy">
            <span className="r-land-eyebrow r-land-rise">
              <span className="r-land-pulse" aria-hidden="true" />A routine anchor
            </span>
            <h1 className="r-land-h1">
              <span className="r-land-rise d1">Drop</span>
              <span className="r-land-rise d2">anchor.</span>
              <span className="r-land-rise d3 r-land-accent">Hold your</span>
              <span className="r-land-rise d3 r-land-accent">rhythm.</span>
            </h1>
            <p className="r-land-lead r-land-rise d4">
              Ankr gives your day a few fixed points to hold on to, so it never drifts
              too far. It starts with meals: snap a photo and the moment is marked.
            </p>
            <div className="r-land-ctas r-land-rise d4">
              <a className="r-land-btn r-land-btn--accent" href={signInHref}>
                Open Ankr
              </a>
              <a className="r-land-btn r-land-btn--line" href="#privacy">
                Safe harbour
              </a>
            </div>
          </div>
          <div className="r-land-rise d3 r-land-hero-phone">
            <PhoneCard />
          </div>
        </section>

        <div className="r-land-ticker" aria-hidden="true">
          <div className="r-land-track">
            {[...TICKER, ...TICKER].map((t, i) => (
              <span className="r-land-tick" key={i}>
                {t}
                <AnchorMark className="r-land-tick-mark" />
              </span>
            ))}
          </div>
        </div>

        <section id="how" className="r-land-section">
          <div className="r-land-wrap r-land-stack-col">
            <h2 className="r-land-h2 r-land-sv r-land-sv-up">
              Set an anchor.
              <br />
              <span className="r-land-quiet">Let the day settle.</span>
            </h2>
            {STEPS.map((s) => (
              <div className="r-land-step r-land-sv r-land-sv-up" key={s.n}>
                <span className="r-land-step-n">{s.n}</span>
                <h3>{s.title}</h3>
                <p>{s.body}</p>
              </div>
            ))}
          </div>
        </section>

        <section className="r-land-section r-land-say-section">
          <div className="r-land-wrap">
            <p className="r-land-say">
              {words.map((w, i) => (
                <span className="r-land-sv r-land-sv-ink" key={i}>
                  {w}{" "}
                </span>
              ))}
            </p>
          </div>
        </section>

        <section className="r-land-section r-land-anchors-section">
          <div className="r-land-wrap r-land-stack-col">
            <h2 className="r-land-h2 r-land-sv r-land-sv-up">
              One anchor
              <br />
              <span className="r-land-quiet">at a time.</span>
            </h2>
            <div className="r-land-grid3">
              {ANCHORS.map((a) => (
                <div
                  className={`r-land-anchor-card r-land-sv r-land-sv-up is-${a.tone}`}
                  key={a.name}
                >
                  <span className="r-land-chip">{a.when}</span>
                  <div>
                    <h3>{a.name}</h3>
                    <p>{a.body}</p>
                  </div>
                </div>
              ))}
            </div>
          </div>
        </section>

        <div className="r-land-wave" aria-hidden="true">
          <svg viewBox="0 0 2400 60" preserveAspectRatio="none">
            <path d="M0 30 Q150 0 300 30 T600 30 T900 30 T1200 30 T1500 30 T1800 30 T2100 30 T2400 30 V60 H0 Z" />
          </svg>
        </div>

        <section
          id="privacy"
          className="r-land-privacy"
          aria-labelledby="privacy-title"
        >
          <div className="r-land-wrap r-land-stack-col r-land-privacy-col">
            <div className="r-land-grid2 r-land-privacy-head">
              <h2 id="privacy-title" className="r-land-yours r-land-sv r-land-sv-grow">
                Yours.
              </h2>
              <p className="r-land-sv r-land-sv-up">
                Your routine is safe in harbour. No ads, no trackers, no selling, no
                sharing. Here is everything Ankr keeps, why, and where it lives.
              </p>
            </div>
            <div className="r-land-grid2">
              {KEPT.map((k) => (
                <div className="r-land-kept r-land-sv r-land-sv-up" key={k.what}>
                  <h3>{k.what}</h3>
                  <p>{k.detail}</p>
                  <p className="r-land-why">
                    <strong>Why</strong> {k.why}
                  </p>
                </div>
              ))}
            </div>
            <div className="r-land-grid3">
              {FACTS.map((f) => (
                <div className="r-land-fact r-land-sv r-land-sv-up" key={f.h}>
                  <span className="r-land-fact-line r-land-sv r-land-sv-draw" />
                  <h3>{f.h}</h3>
                  <p>{f.p}</p>
                </div>
              ))}
            </div>
            <p className="r-land-small">
              {contactEmail ? (
                <>
                  Questions or a concern? Write to{" "}
                  <a href={`mailto:${contactEmail}`}>{contactEmail}</a>.{" "}
                </>
              ) : null}
              Last updated {PRIVACY_UPDATED}.
            </p>
          </div>
        </section>
      </main>

      <footer className="r-land-footer">
        <div className="r-land-wrap r-land-footer-row">
          <h2>Ready to drop anchor?</h2>
          <a className="r-land-btn r-land-btn--accent" href={signInHref}>
            Sign in with Google
          </a>
        </div>
        <div className="r-land-wordmark" aria-hidden="true">
          Ankr
        </div>
      </footer>
      {androidApp && (
        <div className="r-land-toast">
          <Toast
            message="Ankr has an Android app."
            action={{ label: "Get it", href: androidApp.href }}
            onDismiss={androidApp.onDismiss}
          />
        </div>
      )}
    </div>
  );
}
