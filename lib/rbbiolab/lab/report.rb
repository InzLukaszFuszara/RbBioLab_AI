# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

require "cgi"
require "time"
require_relative "../errors"
require_relative "../lab"
require_relative "pdf"
require_relative "../version"
require_relative "../safety/gate"

module RbBioLab
  module Lab
    # The report a project hands to a reader: HTML, and PDF.
    #
    #   report = RbBioLab::Lab::Report.build(project, experiment_id: id,
    #                                        protocol: protocol, lineage: lineage)
    #   RbBioLab::Lab::Report.html(report, "report.html")
    #   RbBioLab::Lab::Report.pdf(report, "report.pdf")
    #
    # The report is the project → construct → experiment → data → conclusion
    # chain, with the protocol version followed, the passage history of the
    # cells and the sealed audit trail beside it. Where a section has nothing
    # behind it the report says so in that section, rather than leaving the
    # reader to assume the work was done.
    #
    # The PDF is written here, with no gem behind it: a small single-font
    # document, because a report that cannot be opened without a dependency is
    # not an archive. Layout is deliberately plain.
    module Report
      # The report's sections, in order, with what each needs.
      SECTIONS = {
        project: "Project", construct: "Construct", protocol: "Protocol",
        sample: "Cells", data: "Raw data", conclusion: "Conclusion",
        audit: "Audit trail"
      }.freeze

      # Said on every report, as the safety gate requires.
      STATEMENT = Safety::RESEARCH_USE_ONLY

      # A built report: sections of lines, ready for either writer.
      Document = Struct.new(:title, :subtitle, :sections, :statement, :created_at,
                            keyword_init: true) do
        # The lines of one section, by its key.
        def section(key) = sections.fetch(key)

        # Sections that had nothing behind them.
        def empty_sections = sections.select { |_, lines| lines.empty? }.keys
      end

      module_function

      # :call-seq:
      #   Report.build(project, experiment_id:, protocol: nil, lineage: nil,
      #                passage_id: nil, audit: nil) -> document
      #
      # Collects the chain for one experiment into a document. Anything not
      # given is reported as not on record.
      def build(project, experiment_id:, protocol: nil, lineage: nil, passage_id: nil, audit: nil)
        trace = project.trace(experiment_id)
        Document.new(
          title: "#{project.name} — #{trace[:experiment][:title]}",
          subtitle: "RbBioLab AI #{RbBioLab::VERSION}",
          sections: {
            project: project_lines(trace),
            construct: construct_lines(trace),
            protocol: protocol_lines(protocol, trace),
            sample: sample_lines(lineage, passage_id),
            data: data_lines(trace),
            conclusion: conclusion_lines(trace),
            audit: audit_lines(audit)
          },
          statement: STATEMENT, created_at: Time.now.utc.iso8601
        ).freeze
      end

      # :call-seq:
      #   Report.html(document, path) -> path
      #
      # Writes the document as a self-contained HTML file.
      def html(document, path)
        File.write(path, html_text(document))
        path
      end

      # :call-seq:
      #   Report.pdf(document, path) -> path
      #
      # Writes the document as a PDF, with no third-party library.
      def pdf(document, path)
        File.binwrite(path, pdf_bytes(document))
        path
      end

      # The bytes of the document as a PDF.
      def pdf_bytes(document)
        lines = [{ text: document.title, size: 18, gap: 4 },
                 { text: "#{document.subtitle} · #{document.created_at}", size: 9, gap: 12 }]
        SECTIONS.each do |key, label|
          lines << { text: label, size: 13, gap: 2 }
          body = document.section(key)
          body = ["Not on record."] if body.empty?
          body.each { |line| lines << { text: "- #{line}" } }
          lines << { text: "", gap: 8 }
        end
        lines << { text: document.statement, size: 9, gap: 0 }
        Pdf.document(lines)
      end

      # The HTML text of a document.
      def html_text(document)
        body = SECTIONS.map do |key, label|
          "<section><h2>#{label}</h2><ul>#{html_items(document.section(key)).join}</ul></section>"
        end
        <<~HTML
          <!DOCTYPE html>
          <html lang="en"><head><meta charset="utf-8">
          <title>#{CGI.escapeHTML(document.title)}</title>
          <style>#{CSS}</style></head>
          <body><h1>#{CGI.escapeHTML(document.title)}</h1>
          <p class="subtitle">#{CGI.escapeHTML(document.subtitle)} · #{document.created_at}</p>
          #{body.join("\n")}
          <footer>#{CGI.escapeHTML(document.statement)}</footer>
          </body></html>
        HTML
      end

      # The list items of one section, or a line saying it has nothing behind it.
      def html_items(lines)
        return ["<li class=\"missing\">Not on record.</li>"] if lines.empty?

        lines.map { |line| "<li>#{CGI.escapeHTML(line)}</li>" }
      end

      # The report's stylesheet, kept inline so the file travels alone.
      CSS = <<~CSS
        body { font: 15px/1.5 system-ui, sans-serif; max-width: 46rem; margin: 2rem auto;
               padding: 0 1rem; color: #1a1a1a; }
        h1 { font-size: 1.5rem; margin-bottom: 0.2rem; }
        .subtitle { color: #666; margin-top: 0; }
        h2 { font-size: 1.05rem; margin-bottom: 0.3rem; border-bottom: 1px solid #ddd; }
        ul { margin-top: 0.3rem; padding-left: 1.2rem; }
        .missing { color: #a33; }
        footer { margin-top: 2rem; padding-top: 0.6rem; border-top: 1px solid #ddd;
                 color: #666; font-size: 0.9rem; }
      CSS

      # The project's own line.
      def project_lines(trace)
        project = trace[:project]
        ["Project: #{project[:name]} (#{project[:id]})",
         "Gene: #{project[:gene] || "not recorded"}"]
      end

      # The construct the experiment used.
      def construct_lines(trace)
        construct = trace[:construct]
        return [] if construct.nil?

        ["#{construct[:name]} — #{construct[:kind]}",
         "Added #{construct[:created_at]}",
         construct[:notes]].compact
      end

      # The protocol version followed, checked against the experiment's record.
      def protocol_lines(protocol, trace)
        return [] if protocol.nil?

        recorded = trace[:experiment][:protocol]
        lines = ["#{protocol.label}, #{protocol.steps.length} steps, " \
                 "#{protocol.duration_min} min hands-on"]
        lines << "Supersedes #{protocol.supersedes[0, 12]}" if protocol.supersedes
        if recorded && recorded != protocol.digest
          lines << "WARNING: the experiment records protocol #{recorded.to_s[0, 12]}, " \
                   "not this version."
        end
        lines + protocol.critical_steps.map { |step| "Critical step #{step.number}: #{step.text}" }
      end

      # The cells, their passage and what the record does not support.
      def sample_lines(lineage, passage_id)
        return [] if lineage.nil? || passage_id.nil?

        summary = lineage.summary(passage_id)
        ["#{summary[:name]} (#{summary[:cell_type]}), passage #{summary[:passage]}",
         "Population doublings since thaw: #{summary[:doublings]} (from the split ratios)",
         *summary[:warnings].map { |warning| "WARNING: #{warning}" }]
      end

      # The raw data files, by path and checksum.
      def data_lines(trace)
        trace[:data].map do |entry|
          checksum = entry[:checksum] ? " (#{entry[:checksum][0, 12]})" : " (no checksum)"
          "#{entry[:kind]}: #{entry[:path]}#{checksum}"
        end
      end

      # The conclusion, when one was recorded.
      def conclusion_lines(trace)
        conclusion = trace[:conclusion]
        return [] if conclusion.nil?

        ["#{conclusion[:text]} (recorded #{conclusion[:recorded_at]})"]
      end

      # The sealed audit trail's state.
      def audit_lines(audit)
        return [] if audit.nil?

        result = Audit.verify(audit)
        if result[:ok]
          ["#{result[:entries]} entries, chain intact",
           "Last digest: #{audit.last[:digest][0, 16]}"]
        else
          ["WARNING: the chain breaks at entry #{result[:broken_at]}: #{result[:reason]}"]
        end
      end
    end
  end
end
