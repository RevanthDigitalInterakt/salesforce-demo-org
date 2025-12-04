/**
 * @description Simple invocable action for Agentforce to save generated content
 *              as a publicly shareable HTML document.
 * @group Agentforce
 * @author Agentforce
 */
public with sharing class ContentToPublicDocument {

    /**
     * @description Request wrapper for invocable method
     */
    public class DocumentRequest {
        @InvocableVariable(label='Generated Content' description='Full generated text (e.g., Markdown) containing title and body' required=true)
        public String content;
    }

    /**
     * @description Result wrapper for invocable method
     */
    public class DocumentResult {
        @InvocableVariable(label='Success')
        public Boolean isSuccess;

        @InvocableVariable(label='Public URL' description='Shareable public link')
        public String publicUrl;

        @InvocableVariable(label='Error Message')
        public String errorMessage;
    }

    /**
     * @description Saves content as an HTML document and returns public shareable links.
     *             Bulkified to handle multiple requests in a single transaction.
     *             Performs all DML using Database methods in USER_MODE.
     * @param requests List of DocumentRequest
     * @return List of DocumentResult in the same order as requests
     */
    @InvocableMethod(
        label='Save Content as Public Document'
        description='Saves content as an HTML document and returns a public shareable link'
        category='Agentforce'
    )
    public static List<DocumentResult> createPublicDocuments(List<DocumentRequest> requests) {
        List<DocumentResult> results = new List<DocumentResult>();

        if (requests == null || requests.isEmpty()) {
            DocumentResult emptyRes = new DocumentResult();
            emptyRes.isSuccess = false;
            emptyRes.errorMessage = 'Requests cannot be empty';
            results.add(emptyRes);
            return results;
        }

        // Prepare to build HTML and ContentVersion in bulk
        List<ContentVersion> toInsertVersions = new List<ContentVersion>();
        Map<Integer, DocumentRequest> indexToRequest = new Map<Integer, DocumentRequest>();
        Map<Id, Integer> versionIdToIndex = new Map<Id, Integer>();

        // Pre-allocate results in order
        for (Integer i = 0; i < requests.size(); i++) {
            results.add(new DocumentResult());
        }

        // Validate and build ContentVersions
        for (Integer i = 0; i < requests.size(); i++) {
            DocumentRequest req = requests[i];
            DocumentResult res = results[i];

            try {
                // Validation
                if (req == null) {
                    throw new DocumentException('Request is null');
                }
                if (String.isBlank(req.content)) {
                    throw new DocumentException('Content cannot be empty');
                }

                // Derive title and file name from content (use first Markdown H1)
                TitleAndFile tf = extractTitleAndFileName(req.content);
                String title = tf.title;
                String cleanFileName = tf.fileName;

                // Build HTML once per request (strip H1 from body to avoid duplication)
                String bodyContent = stripFirstH1(req.content);
                String htmlContent = buildHtmlDocument(bodyContent, title);

                // Prepare ContentVersion (the file)
                ContentVersion cv = new ContentVersion();
                cv.Title = cleanFileName;
                cv.PathOnClient = cleanFileName + '.html';
                cv.VersionData = Blob.valueOf(htmlContent);
                cv.Origin = 'H';

                toInsertVersions.add(cv);
                indexToRequest.put(i, req);
            } catch (Exception e) {
                // Capture validation/build error
                res.isSuccess = false;
                res.errorMessage = e.getMessage();
            }
        }

        // Insert ContentVersions in bulk (USER_MODE)
        if (!toInsertVersions.isEmpty()) {
            Database.SaveResult[] versionResults = Database.insert(toInsertVersions, false, AccessLevel.USER_MODE);
            
            Integer pointer = 0;
            for (Integer i = 0; i < requests.size(); i++) {
                if (indexToRequest.containsKey(i)) {
                    DocumentResult res = results[i];
                    Database.SaveResult sr = versionResults[pointer++];
                    if (sr.isSuccess()) {
                        versionIdToIndex.put(sr.getId(), i);
                    } else {
                        String errMsg = collectErrors(sr.getErrors());
                        res.isSuccess = false;
                        res.errorMessage = errMsg;
                    }
                }
            }
        }

        // Query back ContentVersion to get ContentDocumentId for successfully inserted ones
        if (!versionIdToIndex.isEmpty()) {
            List<ContentVersion> insertedVersions = [
                SELECT Id, ContentDocumentId
                FROM ContentVersion
                WHERE Id IN :versionIdToIndex.keySet()
                WITH USER_MODE
            ];

            // Build ContentDistributions for each successful version
            List<ContentDistribution> toInsertDists = new List<ContentDistribution>();
            List<Integer> orderedReqIndexes = new List<Integer>();

            for (ContentVersion cv : insertedVersions) {
                Integer reqIndex = versionIdToIndex.get(cv.Id);
                DocumentRequest req = requests[reqIndex];
                orderedReqIndexes.add(reqIndex);

                // Re-derive title for the distribution name from content
                TitleAndFile tfForDist = extractTitleAndFileName(req.content);
                String title = tfForDist.title;

                ContentDistribution cd = new ContentDistribution();
                cd.Name = title;
                cd.ContentVersionId = cv.Id;
                cd.PreferencesAllowViewInBrowser = true;
                cd.PreferencesLinkLatestVersion = true;
                cd.PreferencesPasswordRequired = false;
                cd.PreferencesAllowOriginalDownload = true;

                toInsertDists.add(cd);
            }

            if (!toInsertDists.isEmpty()) {
                Database.SaveResult[] distResults = Database.insert(toInsertDists, false, AccessLevel.USER_MODE);

                List<Id> distIds = new List<Id>();
                Map<Id, Integer> distIdToIndex = new Map<Id, Integer>();

                for (Integer dPtr = 0; dPtr < distResults.size(); dPtr++) {
                    Database.SaveResult dsr = distResults[dPtr];
                    Integer reqIndex = orderedReqIndexes[dPtr];
                    DocumentResult res = results[reqIndex];

                    if (dsr.isSuccess()) {
                        distIds.add(dsr.getId());
                        distIdToIndex.put(dsr.getId(), reqIndex);
                    } else {
                        String errMsg = collectErrors(dsr.getErrors());
                        res.isSuccess = false;
                        res.errorMessage = errMsg;
                    }
                }

                // Query DistributionPublicUrl for successful distributions
                if (!distIds.isEmpty()) {
                    List<ContentDistribution> dists = [
                        SELECT Id, DistributionPublicUrl
                        FROM ContentDistribution
                        WHERE Id IN :distIds
                        WITH USER_MODE
                    ];
                    for (ContentDistribution d : dists) {
                        Integer reqIndex = distIdToIndex.get(d.Id);
                        DocumentResult res = results[reqIndex];
                        res.isSuccess = true;
                        res.publicUrl = d.DistributionPublicUrl;
                    }
                }
            }
        }

        return results;
    }

    /**
     * @description Helper to build a full HTML document around provided content.
     */
    private static String buildHtmlDocument(String content, String title) {
        String html =
            '<!DOCTYPE html>\n' +
            '<html>\n' +
            '<head>\n' +
            '  <meta charset="UTF-8">\n' +
            '  <title>' + title.escapeHtml4() + '</title>\n' +
            '  <style>\n' +
            '    body { font-family: Arial, sans-serif; max-width: 800px; margin: 40px auto; padding: 20px; line-height: 1.6; color: #333; }\n' +
            '    h1 { color: #0070d2; border-bottom: 2px solid #0070d2; padding-bottom: 10px; }\n' +
            '    h2 { color: #0070d2; margin-top: 30px; }\n' +
            '    h3 { color: #444; margin-top: 25px; }\n' +
            '    pre { background: #f4f4f4; padding: 15px; border-radius: 5px; overflow-x: auto; }\n' +
            '    code { background: #f4f4f4; padding: 2px 6px; border-radius: 3px; font-family: monospace; }\n' +
            '    a { color: #0070d2; text-decoration: none; }\n' +
            '    a:hover { text-decoration: underline; }\n' +
            '    strong { font-weight: bold; }\n' +
            '    em { font-style: italic; }\n' +
            '    ul, ol { margin: 15px 0; padding-left: 30px; }\n' +
            '    li { margin: 5px 0; }\n' +
            '    .footer { margin-top: 40px; font-size: 12px; color: #888; border-top: 1px solid #ddd; padding-top: 10px; }\n' +
            '  </style>\n' +
            '</head>\n' +
            '<body>\n' +
            '  <h1>' + title.escapeHtml4() + '</h1>\n' +
            '  <div>' + formatContent(content) + '</div>\n' +
            '  <div class="footer">Generated by Agentforce on ' + System.now().format('MMMM d, yyyy') + '</div>\n' +
            '</body>\n' +
            '</html>';

        return html;
    }

    /**
     * @description Formats raw Markdown content to HTML with basic Markdown support.
     */
    private static String formatContent(String content) {
        if (String.isBlank(content)) {
            return '';
        }

        // Split into lines for processing
        String normalized = content.replace('\r\n', '\n').replace('\r', '\n');
        List<String> lines = normalized.split('\n');
        List<String> htmlLines = new List<String>();
        Boolean inCodeBlock = false;

        for (String line : lines) {
            // Handle code blocks
            if (line.trim().startsWith('```')) {
                if (inCodeBlock) {
                    htmlLines.add('</pre>');
                    inCodeBlock = false;
                } else {
                    htmlLines.add('<pre>');
                    inCodeBlock = true;
                }
                continue;
            }

            if (inCodeBlock) {
                htmlLines.add(line.escapeHtml4());
                continue;
            }

            // Process normal lines
            String processed = line.escapeHtml4();

            // Headers (H2, H3 - H1 is already used for title)
            if (processed.trim().startsWith('### ')) {
                processed = '<h3>' + processed.trim().substring(4) + '</h3>';
                htmlLines.add(processed);
                continue;
            }
            if (processed.trim().startsWith('## ')) {
                processed = '<h2>' + processed.trim().substring(3) + '</h2>';
                htmlLines.add(processed);
                continue;
            }

            // Unordered list items
            if (processed.trim().startsWith('- ') || processed.trim().startsWith('* ')) {
                processed = '<li>' + processed.trim().substring(2) + '</li>';
                htmlLines.add(processed);
                continue;
            }

            // Ordered list items (simple pattern: "1. ", "2. ", etc.)
            if (processed.trim().length() > 2) {
                String trimmed = processed.trim();
                Integer dotIndex = trimmed.indexOf('. ');
                if (dotIndex > 0 && dotIndex <= 3) {
                    String numPart = trimmed.substring(0, dotIndex);
                    if (numPart.isNumeric()) {
                        processed = '<li>' + trimmed.substring(dotIndex + 2) + '</li>';
                        htmlLines.add(processed);
                        continue;
                    }
                }
            }

            // Inline formatting: bold (**text** or __text__)
            processed = applyInlineFormatting(processed);

            // Empty lines become paragraph breaks
            if (String.isBlank(processed)) {
                htmlLines.add('</p><p>');
            } else {
                htmlLines.add(processed + '<br/>');
            }
        }

        // Close any open code block
        if (inCodeBlock) {
            htmlLines.add('</pre>');
        }

        String result = '<p>' + String.join(htmlLines, '\n') + '</p>';
        
        // Clean up empty paragraphs and redundant tags
        result = result.replace('<p></p>', '');
        result = result.replace('<p><br/></p>', '');
        result = result.replace('<br/></p><p>', '</p><p>');

        return result;
    }

    /**
     * @description Applies inline Markdown formatting (bold, italic, inline code, links).
     */
    private static String applyInlineFormatting(String text) {
        if (String.isBlank(text)) {
            return text;
        }

        // Bold: **text** -> <strong>text</strong>
        text = applyPattern(text, '\\*\\*([^*]+)\\*\\*', '<strong>$1</strong>');
        
        // Bold: __text__ -> <strong>text</strong>
        text = applyPattern(text, '__([^_]+)__', '<strong>$1</strong>');
        
        // Italic: *text* -> <em>text</em> (but not inside bold)
        text = applyPattern(text, '(?<!\\*)\\*([^*]+)\\*(?!\\*)', '<em>$1</em>');
        
        // Italic: _text_ -> <em>text</em> (but not inside bold)
        text = applyPattern(text, '(?<!_)_([^_]+)_(?!_)', '<em>$1</em>');
        
        // Inline code: `code` -> <code>code</code>
        text = applyPattern(text, '`([^`]+)`', '<code>$1</code>');
        
        // Links: [text](url) -> <a href="url">text</a>
        text = applyPattern(text, '\\[([^\\]]+)\\]\\(([^)]+)\\)', '<a href="$2" target="_blank">$1</a>');

        return text;
    }

    /**
     * @description Helper to apply regex pattern replacement.
     */
    private static String applyPattern(String input, String pattern, String replacement) {
        System.Pattern p = System.Pattern.compile(pattern);
        System.Matcher m = p.matcher(input);
        return m.replaceAll(replacement);
    }

    /**
     * @description Strips the first Markdown H1 line from content to avoid duplication.
     */
    private static String stripFirstH1(String content) {
        if (String.isBlank(content)) {
            return content;
        }

        String normalized = content.replace('\r\n', '\n').replace('\r', '\n');
        List<String> lines = normalized.split('\n');
        List<String> resultLines = new List<String>();
        Boolean foundH1 = false;

        for (String line : lines) {
            String trimmed = line.trim();
            if (!foundH1 && trimmed.startsWith('# ')) {
                foundH1 = true;
                continue; // Skip the first H1
            }
            resultLines.add(line);
        }

        return String.join(resultLines, '\n');
    }

    private static String collectErrors(Database.Error[] errs) {
        List<String> messages = new List<String>();
        if (errs != null) {
            for (Database.Error e : errs) {
                if (e == null) continue;
                messages.add(e.getMessage());
            }
        }
        return String.join(messages, '; ');
    }

    public class DocumentException extends Exception {}

    // Helper DTO for extracted title and filename
    private class TitleAndFile {
        String title;
        String fileName;
        TitleAndFile(String t, String f) {
            this.title = t;
            this.fileName = f;
        }
    }

    /**
     * Extracts the first Markdown H1 (# Heading) as title and derives a sanitized filename.
     * Fallbacks:
     * - If no H1 found, uses first non-empty line as title.
     * - If still blank, defaults to 'document'.
     * File name is lowercased, spaces -> underscores, invalid chars removed, default 'document'.
     */
    private static TitleAndFile extractTitleAndFileName(String content) {
        String defaultBase = 'document';
        if (String.isBlank(content)) {
            return new TitleAndFile(defaultBase, defaultBase);
        }

        // Normalize line endings and split
        String normalized = content.replace('\r\n', '\n').replace('\r', '\n');
        List<String> lines = normalized.split('\n');

        String title = null;
        for (String line : lines) {
            if (String.isBlank(line)) continue;
            // Match Markdown H1: starts with "# " ignoring leading spaces
            String trimmed = line.trim();
            if (trimmed.startsWith('# ')) {
                title = trimmed.substring(2).trim();
                break;
            }
        }
        // Fallback: first non-empty line
        if (String.isBlank(title)) {
            for (String line : lines) {
                if (!String.isBlank(line)) {
                    title = line.trim();
                    break;
                }
            }
        }
        if (String.isBlank(title)) {
            title = defaultBase;
        }

        // Derive filename from title
        String fileBase = title.toLowerCase();
        // Replace spaces with underscores
        fileBase = fileBase.replaceAll('\\s+', '_');
        // Remove anything not a-z, 0-9, underscore or hyphen
        fileBase = fileBase.replaceAll('[^a-z0-9_\\-]', '');
        if (String.isBlank(fileBase)) {
            fileBase = defaultBase;
        }

        return new TitleAndFile(title, fileBase);
    }
}