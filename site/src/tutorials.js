// SPDX-License-Identifier: GPL-3.0-or-later
//
// The tutorials themselves are the Markdown files under docs/tutorials: the
// site renders those rather than carrying a second copy of the text, so a
// correction made in the repository cannot go missing here.
import { marked } from "marked";

const files = import.meta.glob("../../docs/tutorials/*.md", {
  query: "?raw",
  import: "default",
  eager: true
});

const BASE = import.meta.env.BASE_URL;

// The crop each tutorial is about, for the card and the colour of its badge.
const CROPS = {
  "01": { crop: "Rice", disease: "Bacterial blight", strategy: "Editing a promoter, not a gene" },
  "02": { crop: "Wheat", disease: "Powdery mildew", strategy: "Specificity in a hexaploid" },
  "03": { crop: "Tomato", disease: "Powdery mildew", strategy: "A deletion between two cuts" },
  "04": { crop: "Cassava", disease: "Brown streak disease", strategy: "What a cut actually leaves" },
  "05": { crop: "Banana", disease: "Streak disease", strategy: "A target the reference lacks" }
};

// Markdown image and link paths are written to work on GitHub, where the file
// sits beside its images. Here the images are served from the site's base.
function withBase(markdown) {
  return markdown
    .replace(/\]\(images\//g, `](${BASE}images/`)
    .replace(/\]\(0(\d)-[a-z-]+\.md\)/g, "](#/0$1)");
}

// The first heading of a file, without its number.
function titleOf(markdown) {
  const heading = markdown.match(/^#\s+(.+)$/m);
  return heading ? heading[1].replace(/^\d+\.\s*/, "") : "Untitled";
}

export const tutorials = Object.entries(files)
  .filter(([path]) => /\d\d-/.test(path))
  .map(([path, markdown]) => {
    const id = path.match(/(\d\d)-/)[1];
    return {
      id,
      slug: path.split("/").pop().replace(/\.md$/, ""),
      title: titleOf(markdown),
      html: marked.parse(withBase(markdown)),
      source: `https://github.com/InzLukaszFuszara/RbBioLab_AI/blob/main/docs/tutorials/${path
        .split("/")
        .pop()}`,
      ...CROPS[id]
    };
  })
  .sort((one, other) => one.id.localeCompare(other.id));

// The index page's own text, from the same directory.
const readme = files["../../docs/tutorials/README.md"];
export const intro = readme ? marked.parse(withBase(readme)) : "";
