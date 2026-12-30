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

// What each tutorial is about, for its card and for the order of the lists.
// "kind" separates the crop projects, the farm-animal ones and the human ones,
// which the index page shows as three groups.
const SUBJECTS = {
  "01": { kind: "crop", crop: "Rice", disease: "Bacterial blight", strategy: "Editing a promoter, not a gene" },
  "02": { kind: "crop", crop: "Wheat", disease: "Powdery mildew", strategy: "Specificity in a hexaploid" },
  "03": { kind: "crop", crop: "Tomato", disease: "Powdery mildew", strategy: "A deletion between two cuts" },
  "04": { kind: "crop", crop: "Cassava", disease: "Brown streak disease", strategy: "What a cut actually leaves" },
  "05": { kind: "crop", crop: "Banana", disease: "Streak disease", strategy: "A target the reference lacks" },
  "06": { kind: "animal", crop: "Pig", disease: "PRRS", strategy: "Removing one exon, keeping the frame" },
  "07": { kind: "animal", crop: "Chicken", disease: "Avian leukosis J", strategy: "A donor that removes one amino acid" },
  "08": { kind: "animal", crop: "Cattle", disease: "BLAD", strategy: "Base editing, decided by the bystander" },
  "09": { kind: "animal", crop: "Sheep", disease: "Classical scrapie", strategy: "Designing against a population" },
  "10": { kind: "animal", crop: "Cattle", disease: "Vertebral malformation", strategy: "When base editing does not apply" },
  "11": { kind: "human", crop: "Sickle cell disease", disease: "BCL11A enhancer", strategy: "Editing an enhancer, not a gene" },
  "12": { kind: "human", crop: "Sickle cell disease", disease: "HBB codon 6", strategy: "The motif decides which editor" },
  "13": { kind: "human", crop: "Transthyretin amyloidosis", disease: "TTR knockout", strategy: "A particle, and the refused dose" },
  "14": { kind: "human", crop: "Leber congenital amaurosis 10", disease: "CEP290 intron 26", strategy: "An allele that changes no residue" },
  "15": { kind: "human", crop: "Duchenne muscular dystrophy", disease: "Exon 51", strategy: "Arithmetic as the design decision" },
  "16": { kind: "human", crop: "Haemophilia B", disease: "Factor IX Padua", strategy: "Installing a variant, not reverting one" },
  "17": { kind: "human", crop: "Cystic fibrosis", disease: "CFTR F508del", strategy: "Prime editing, with no break" },
  "18": { kind: "human", crop: "Huntington disease", disease: "A motif-making variant", strategy: "A variant used as a switch" },
  "19": { kind: "human", crop: "Familial hypercholesterolaemia", disease: "PCSK9 promoter", strategy: "Silencing without cutting" },
  "20": { kind: "human", crop: "X-linked SCID", disease: "IL2RG cassette", strategy: "Adding a gene instead of editing" }
};

// Markdown image and link paths are written to work on GitHub, where the file
// sits beside its images. Here the images are served from the site's base.
function withBase(markdown) {
  return markdown
    .replace(/\]\(images\//g, `](${BASE}images/`)
    .replace(/\]\((\d\d)-[a-z0-9-]+\.md\)/g, "](#/$1)");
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
      ...SUBJECTS[id]
    };
  })
  .sort((one, other) => one.id.localeCompare(other.id));

// The index page's own text, from the same directory.
const readme = files["../../docs/tutorials/README.md"];
export const intro = readme ? marked.parse(withBase(readme)) : "";
