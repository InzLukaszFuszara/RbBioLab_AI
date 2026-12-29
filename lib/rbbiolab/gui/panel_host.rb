# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

module RbBioLab
  module Gui
    # The window's panel openers: each one hides the work area and puts a
    # panel in its place.
    #
    # They live here rather than in MainWindow so that the window stays the
    # frame around the work and does not grow a method per feature area.
    module PanelHost
      # :call-seq:
      #   host(panel) -> Gtk::ScrolledWindow
      #
      # Puts a panel in the work area inside a scroller. The scroller is not a
      # detail: a panel whose longest line is wider than the window would
      # otherwise widen the window itself and push the research-use-only banner
      # off the edge, which the compliance-packet visual scenario caught.
      def host(panel)
        scroller = Gtk::ScrolledWindow.new
        scroller.set_policy(:automatic, :automatic)
        scroller.vexpand = true
        scroller.child = panel
        @work_area.visible = false
        # One panel at a time. Opening a second without taking the first away
        # stacked them down the window, which is how a ribbon full of working
        # commands turns into an unreadable window.
        @root.remove(@hosted_panel) if @hosted_panel
        @root.append(scroller)
        @hosted_panel = scroller
      end

      # :call-seq:
      #   show_report(title, lines) -> Gtk::ScrolledWindow
      #
      # Shows a plain list of lines under a heading. The ribbon's commands that
      # answer with a list — the published biodistribution studies, the
      # programme milestones, the toxicology studies, the statutes — use this
      # rather than each growing a panel of its own.
      def show_report(title, lines)
        panel = Gtk::Box.new(:vertical, 4)
        panel.name = MainWindow::WIDGET_IDS[:report]
        %i[margin_top margin_start margin_end].each { |margin| panel.send("#{margin}=", 16) }
        panel.append(heading(title))
        Array(lines).each { |text| panel.append(line(text)) }
        @report_panel = host(panel)
      end

      # :call-seq:
      #   show_plasmid(construct, enzymes: []) -> Gtk::ScrolledWindow
      #
      # Shows a construct's map in the work area, in a scroller: a summary line, the features
      # annotated on it, and the fragments the named enzymes would cut it into.
      # The panel itself is built by PlasmidPanel.
      def show_plasmid(construct, enzymes: [])
        @plasmid_panel = host(PlasmidPanel.build(self, construct, enzymes))
      end

      # :call-seq:
      #   show_delivery(payload, vector: nil) -> Gtk::ScrolledWindow
      #
      # Shows a delivery plan in the work area: the payload's chemistry, the
      # vector carrying it and the warnings both of them carry. The panel is
      # built by DeliveryPanel.
      def show_delivery(payload, vector: nil)
        @delivery_panel = host(DeliveryPanel.build(self, payload, vector))
      end

      # :call-seq:
      #   show_amplicon(report, structural: nil) -> Gtk::ScrolledWindow
      #
      # Shows an amplicon report in the work area: the editing rate with its
      # denominator, the alleles behind it, the indel spectrum and the
      # warnings. The panel is built by AmpliconPanel.
      def show_amplicon(report, structural: nil)
        @amplicon_panel = host(AmpliconPanel.build(self, report, structural: structural))
      end

      # :call-seq:
      #   show_notebook(document, gaps: []) -> Gtk::ScrolledWindow
      #
      # Shows the record behind an experiment in the work area: the report's
      # sections, then the gaps the register found. The panel is built by
      # NotebookPanel.
      def show_notebook(document, gaps: [])
        @notebook_panel = host(NotebookPanel.build(self, document, gaps: gaps))
      end

      # :call-seq:
      #   show_compliance(packet, verdict:) -> Gtk::ScrolledWindow
      #
      # Shows the submission packet in the work area: the gate's verdict, the
      # sections RbBioLab AI prepared, and the documents still to be written.
      # The panel is built by CompliancePanel.
      def show_compliance(packet, verdict:)
        @compliance_panel = host(CompliancePanel.build(self, packet, verdict: verdict))
      end

      # :call-seq:
      #   show_fold(fold, assignment: nil) -> Gtk::ScrolledWindow
      #
      # Shows an RNA's fold in the work area, with what its energy rests on,
      # and a protein's secondary structure where one was assigned. The panel
      # is built by FoldPanel.
      def show_fold(fold, assignment: nil)
        @fold_panel = host(FoldPanel.build(self, fold, assignment: assignment))
      end

      # :call-seq:
      #   show_sources(sources) -> Gtk::ScrolledWindow
      #
      # Shows the reference-data sources in the work area, each with the
      # licence it carries and a mark where its terms are restricted. The
      # panel is built by SourcesPanel.
      def show_sources(sources)
        @sources_panel = host(SourcesPanel.build(self, sources))
      end

      # :call-seq:
      #   show_programme(dossier, verdicts: [], gaps: [], span: nil) -> Gtk::ScrolledWindow
      #
      # Shows the translational path in the work area: the gates and what each
      # one is waiting on, the questions the animal models leave unanswered,
      # the planning range, and the dossier's outstanding documents. The panel
      # is built by ProgrammePanel.
      def show_programme(dossier, verdicts: [], gaps: [], span: nil)
        @programme_panel = host(ProgrammePanel.build(self, dossier, verdicts: verdicts,
                                                                    gaps: gaps, span: span))
      end
    end
  end
end
