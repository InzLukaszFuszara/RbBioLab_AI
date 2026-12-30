// SPDX-License-Identifier: GPL-3.0-or-later
import React, { useEffect, useState } from "react";
import { tutorials, intro } from "./tutorials.js";

// Which tutorial the location hash names, or null for the index.
function routeOf(hash) {
  const match = hash.match(/#\/(\d\d)/);
  return match ? match[1] : null;
}

// The banner the application itself shows in every window, kept here for the
// same reason: a reader who arrives at one screenshot should not have to look
// for it.
function ResearchBanner() {
  return (
    <div className="alert alert-warning rounded-0 border-0 text-center mb-0 small">
      <strong>Research use only.</strong> Nothing on this page is validated or approved for use
      in humans, none of it is medical or agronomic advice, and no edited line described here is
      cleared for release anywhere.
    </div>
  );
}

function Nav({ current, onGo }) {
  return (
    <nav className="navbar navbar-expand-lg bg-body-tertiary border-bottom">
      <div className="container">
        <a className="navbar-brand fw-semibold" href="#/" onClick={() => onGo(null)}>
          RbBioLab AI
        </a>
        <span className="navbar-text d-none d-md-inline">Twenty projects, run through the window</span>
        <div className="ms-auto">
          <select
            className="form-select form-select-sm"
            value={current ?? ""}
            onChange={(event) => onGo(event.target.value || null)}
            aria-label="Choose a tutorial"
          >
            <option value="">All twenty</option>
            {tutorials.map((tutorial) => (
              <option key={tutorial.id} value={tutorial.id}>
                {tutorial.id}. {tutorial.crop} — {tutorial.disease}
              </option>
            ))}
          </select>
        </div>
      </div>
    </nav>
  );
}

function Card({ tutorial, onGo }) {
  return (
    <div className="col-md-6 col-xl-4">
      <div className="card h-100 shadow-sm">
        <div className="card-body d-flex flex-column">
          <div className="d-flex justify-content-between align-items-start">
            <h2 className="h5 card-title">
              {tutorial.crop} — {tutorial.disease}
            </h2>
            <span
              className={`badge ${
                {
                  crop: "text-bg-success",
                  animal: "text-bg-primary",
                  human: "text-bg-dark"
                }[tutorial.kind]
              }`}
            >
              {tutorial.id}
            </span>
          </div>
          <p className="card-text text-body-secondary flex-grow-1">{tutorial.strategy}</p>
          <button type="button" className="btn btn-primary" onClick={() => onGo(tutorial.id)}>
            Read the tutorial
          </button>
        </div>
      </div>
    </div>
  );
}

function Index({ onGo }) {
  return (
    <>
      <header className="py-5 bg-body-tertiary border-bottom">
        <div className="container">
          <h1 className="display-6">Twenty published projects, run end to end</h1>
          <p className="lead mb-0">
            Each tutorial takes a published genome-editing project on a disease of a crop, a farm
            animal or a person, runs it through RbBioLab AI&rsquo;s window on the real locus, and
            shows what the application answers where the authors already know what the answer was.
            The ten human projects are somatic; the application refuses germline editing, and
            refuses a dose for a person at every window.
          </p>
        </div>
      </header>
      <main className="container py-4">
        {[
          { kind: "crop", heading: "Crops" },
          { kind: "animal", heading: "Farm animals" },
          { kind: "human", heading: "People (somatic only)" }
        ].map((group) => (
          <section key={group.kind} className="mb-5">
            <h2 className="h4 mb-3">{group.heading}</h2>
            <div className="row g-4">
              {tutorials
                .filter((tutorial) => tutorial.kind === group.kind)
                .map((tutorial) => (
                  <Card key={tutorial.id} tutorial={tutorial} onGo={onGo} />
                ))}
            </div>
          </section>
        ))}
        <div className="tutorial-body" dangerouslySetInnerHTML={{ __html: intro }} />
      </main>
    </>
  );
}

function Tutorial({ tutorial, onGo }) {
  const index = tutorials.indexOf(tutorial);
  const previous = tutorials[index - 1];
  const next = tutorials[index + 1];
  return (
    <main className="container py-4">
      <div className="row">
        <aside className="col-lg-3 order-lg-2 mb-4">
          <div className="sidebar-sticky">
            <div className="list-group">
              {tutorials.map((entry) => (
                <button
                  type="button"
                  key={entry.id}
                  className={`list-group-item list-group-item-action${
                    entry.id === tutorial.id ? " active" : ""
                  }`}
                  onClick={() => onGo(entry.id)}
                >
                  {entry.id}. {entry.crop}
                </button>
              ))}
            </div>
            <a className="btn btn-outline-secondary btn-sm w-100 mt-3" href={tutorial.source}>
              This page in the repository
            </a>
          </div>
        </aside>
        <article className="col-lg-9 order-lg-1">
          <div className="tutorial-body" dangerouslySetInnerHTML={{ __html: tutorial.html }} />
          <nav className="d-flex justify-content-between border-top pt-3 mt-4">
            <button
              type="button"
              className="btn btn-link px-0"
              disabled={!previous}
              onClick={() => previous && onGo(previous.id)}
            >
              {previous ? `← ${previous.crop}` : ""}
            </button>
            <button
              type="button"
              className="btn btn-link px-0"
              disabled={!next}
              onClick={() => next && onGo(next.id)}
            >
              {next ? `${next.crop} →` : ""}
            </button>
          </nav>
        </article>
      </div>
    </main>
  );
}

export default function App() {
  const [route, setRoute] = useState(routeOf(window.location.hash));

  useEffect(() => {
    const listen = () => setRoute(routeOf(window.location.hash));
    window.addEventListener("hashchange", listen);
    return () => window.removeEventListener("hashchange", listen);
  }, []);

  const go = (id) => {
    window.location.hash = id ? `#/${id}` : "#/";
    window.scrollTo({ top: 0 });
  };

  const current = tutorials.find((tutorial) => tutorial.id === route);

  return (
    <>
      <ResearchBanner />
      <Nav current={route} onGo={go} />
      {current ? <Tutorial tutorial={current} onGo={go} /> : <Index onGo={go} />}
      <footer className="border-top py-4 mt-5">
        <div className="container small text-body-secondary">
          <p className="mb-1">
            RbBioLab AI is GPL-3.0-or-later; this page and the tutorials are CC BY-SA 4.0. The
            sequences the tutorials work on come from Ensembl Plants (Apache-2.0) and NCBI (US
            Government public domain) and are fetched by{" "}
            <code>tools/fetch_crop_examples.rb</code>.
          </p>
          <p className="mb-0">
            Every screenshot is a frame captured from the real GTK4 window by a visual scenario in
            this repository.
          </p>
        </div>
      </footer>
    </>
  );
}
