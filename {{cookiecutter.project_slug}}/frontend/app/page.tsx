import { checkBackend } from "../lib/health";

export const dynamic = "force-dynamic";

export default async function Home() {
  const ready = await checkBackend();
  return (
    <main className="page-shell">
      <header className="page-bar border-b border-divider">
        <strong className="wordmark">{{ cookiecutter.project_name }}</strong>
        <span>Local development</span>
      </header>
      <section className="my-auto py-12">
        <p className="eyebrow">Development workspace</p>
        <h1 className="headline my-6 text-[clamp(2.8rem,9vw,7rem)] wrap-anywhere">Welcome to<br/><em className="text-accent">{{ cookiecutter.project_name }}</em></h1>
        <p className="max-w-[30em] text-[1.15rem]">Next.js is running. Check the database connection below or open Django admin to manage your project.</p>
      </section>
      <footer className="page-bar border-t border-divider">
        <span className={ready ? "inline-flex items-center gap-2" : "inline-flex items-center gap-2 text-accent"}>
          <span aria-hidden="true" className={ready ? "size-2.5 rounded-full bg-success" : "size-2.5 rounded-full bg-current"} />
          {ready ? "Django and PostgreSQL connected" : "Backend unavailable"}
        </span>
        <a href={process.env.ADMIN_URL ?? "http://localhost:{{ cookiecutter.backend_port }}/admin/"}>Django admin &rarr;</a>
      </footer>
    </main>
  );
}
