@IsTest
private class ContentToPublicDocumentTest {

    @TestSetup
    static void setupData() {
        // No org data required. Files will be created by the test itself.
    }

    @IsTest
    static void testCreateSinglePublicDocument_Success() {
        // Arrange
        ContentToPublicDocument.DocumentRequest req = new ContentToPublicDocument.DocumentRequest();
        // Use Markdown H1 to drive title/filename extraction
        req.content = '# My Title\nHello World\nSecond Line';

        // Act
        Test.startTest();
        List<ContentToPublicDocument.DocumentResult> results =
            ContentToPublicDocument.createPublicDocuments(new List<ContentToPublicDocument.DocumentRequest>{ req });
        Test.stopTest();

        // Assert
        System.assertEquals(1, results.size(), 'One result expected');
        ContentToPublicDocument.DocumentResult r = results[0];
        System.assertEquals(true, r.isSuccess, 'Expected success true');
        System.assertNotEquals(null, r.publicUrl, 'Public URL should be populated');
        System.assertEquals(true, r.publicUrl.startsWith('http'), 'Public URL should look like a link');
        System.assertEquals(null, r.errorMessage, 'No error expected');

        // Additionally verify that a ContentVersion exists with HTML filename
        ContentVersion cv = [
            SELECT Id, Title, FileType, PathOnClient, Origin
            FROM ContentVersion
            ORDER BY CreatedDate DESC
            LIMIT 1
        ];
        System.assertNotEquals(null, cv, 'A ContentVersion should have been created');
        System.assertEquals('my_title', cv.Title, 'Filename should be derived from H1, lowercased and underscored');
        System.assertEquals('H', cv.Origin, 'Origin should be H (Chatter/HTML)');
        System.assertEquals(true, cv.PathOnClient.endsWith('.html'), 'Expected an HTML file');
    }

    @IsTest
    static void testCreateMultiplePublicDocuments_Bulk() {
        // Arrange
        List<ContentToPublicDocument.DocumentRequest> reqs = new List<ContentToPublicDocument.DocumentRequest>();
        for (Integer i = 0; i < 5; i++) {
            ContentToPublicDocument.DocumentRequest req = new ContentToPublicDocument.DocumentRequest();
            req.content = '# Bulk File ' + i + '\nLine 2';
            reqs.add(req);
        }

        // Act
        Test.startTest();
        List<ContentToPublicDocument.DocumentResult> results =
            ContentToPublicDocument.createPublicDocuments(reqs);
        Test.stopTest();

        // Assert
        System.assertEquals(5, results.size(), 'Five results expected');
        for (Integer i = 0; i < results.size(); i++) {
            System.assertEquals(true, results[i].isSuccess, 'Each bulk item should succeed, index ' + i);
            System.assertNotEquals(null, results[i].publicUrl, 'Public URL should be returned for index ' + i);
            System.assertEquals(null, results[i].errorMessage, 'No error expected for index ' + i);
        }
    }

    @IsTest
    static void testValidationErrors_PerItem() {
        // Arrange: one good, one bad (empty content)
        ContentToPublicDocument.DocumentRequest good = new ContentToPublicDocument.DocumentRequest();
        good.content = '# GoodName\nGood content';

        ContentToPublicDocument.DocumentRequest noContent = new ContentToPublicDocument.DocumentRequest();
        noContent.content = '';

        List<ContentToPublicDocument.DocumentRequest> reqs = new List<ContentToPublicDocument.DocumentRequest>{ good, noContent };

        // Act
        Test.startTest();
        List<ContentToPublicDocument.DocumentResult> results =
            ContentToPublicDocument.createPublicDocuments(reqs);
        Test.stopTest();

        // Assert order and per-item outcomes
        System.assertEquals(2, results.size(), 'Two results expected');

        System.assertEquals(true, results[0].isSuccess, 'First should succeed');
        System.assertNotEquals(null, results[0].publicUrl, 'First should have URL');
        System.assertEquals(null, results[0].errorMessage, 'First should have no error');

        System.assertEquals(false, results[1].isSuccess, 'Second should fail due to empty content');
        System.assert(results[1].errorMessage != null && results[1].errorMessage.contains('Content cannot be empty'),
                      'Second error should mention content empty');
    }

    @IsTest
    static void testEscapingAndFormatting() {
        // Arrange: include characters that must be escaped and multiple newlines
        ContentToPublicDocument.DocumentRequest req = new ContentToPublicDocument.DocumentRequest();
        req.content = '# Escape <> " & Test\nLine & One <tag>\n\nLine "Two"';

        // Act
        Test.startTest();
        List<ContentToPublicDocument.DocumentResult> results =
            ContentToPublicDocument.createPublicDocuments(new List<ContentToPublicDocument.DocumentRequest>{ req });
        Test.stopTest();

        // Assert
        System.assertEquals(1, results.size(), 'One result expected');
        System.assertEquals(true, results[0].isSuccess, 'Expected success');
        System.assertNotEquals(null, results[0].publicUrl, 'Public URL should be populated');

        // Validate sanitized filename effect
        ContentVersion cv = [
            SELECT Id, Title, PathOnClient
            FROM ContentVersion
            ORDER BY CreatedDate DESC
            LIMIT 1
        ];
        // Title/filename derived from H1, sanitized to lowercase and underscores with non-alnum removed
        System.assertEquals('escape_test', cv.Title, 'Sanitized title should become escape_test');
        System.assertEquals(true, cv.PathOnClient.endsWith('.html'), 'Expected an HTML file');
    }

    @IsTest
    static void testMarkdownFormatting() {
        // Arrange: test various Markdown features
        ContentToPublicDocument.DocumentRequest req = new ContentToPublicDocument.DocumentRequest();
        req.content = '# Markdown Test\n' +
                      '## Subheading\n' +
                      'This is **bold** and this is *italic*.\n' +
                      '- List item 1\n' +
                      '- List item 2\n' +
                      '```\n' +
                      'code block\n' +
                      '```\n' +
                      'Check out [this link](https://example.com)';

        // Act
        Test.startTest();
        List<ContentToPublicDocument.DocumentResult> results =
            ContentToPublicDocument.createPublicDocuments(new List<ContentToPublicDocument.DocumentRequest>{ req });
        Test.stopTest();

        // Assert
        System.assertEquals(1, results.size(), 'One result expected');
        System.assertEquals(true, results[0].isSuccess, 'Expected success');
        System.assertNotEquals(null, results[0].publicUrl, 'Public URL should be populated');
    }

    @IsTest
    static void testH1NotDuplicated() {
        // Arrange: The H1 should appear only once in the output (as the page title)
        ContentToPublicDocument.DocumentRequest req = new ContentToPublicDocument.DocumentRequest();
        req.content = '# Document Title\nBody content here';

        // Act
        Test.startTest();
        List<ContentToPublicDocument.DocumentResult> results =
            ContentToPublicDocument.createPublicDocuments(new List<ContentToPublicDocument.DocumentRequest>{ req });
        Test.stopTest();

        // Assert
        System.assertEquals(true, results[0].isSuccess, 'Expected success');
        
        // Verify content doesn't contain duplicate H1
        ContentVersion cv = [
            SELECT Id, VersionData
            FROM ContentVersion
            ORDER BY CreatedDate DESC
            LIMIT 1
        ];
        String htmlContent = cv.VersionData.toString();
        
        // Count occurrences of the title - should appear exactly once in H1 tag
        Integer h1Count = htmlContent.countMatches('<h1>Document Title</h1>');
        System.assertEquals(1, h1Count, 'H1 should appear exactly once');
        
        // Body should NOT contain the raw H1 markdown
        System.assertEquals(false, htmlContent.contains('# Document Title'), 
                           'Raw H1 markdown should be stripped from body');
    }

    @IsTest
    static void testNoH1Fallback() {
        // Arrange: content without H1 should use first line as title
        ContentToPublicDocument.DocumentRequest req = new ContentToPublicDocument.DocumentRequest();
        req.content = 'First Line Title\nSecond line content';

        // Act
        Test.startTest();
        List<ContentToPublicDocument.DocumentResult> results =
            ContentToPublicDocument.createPublicDocuments(new List<ContentToPublicDocument.DocumentRequest>{ req });
        Test.stopTest();

        // Assert
        System.assertEquals(true, results[0].isSuccess, 'Expected success');
        
        ContentVersion cv = [
            SELECT Id, Title
            FROM ContentVersion
            ORDER BY CreatedDate DESC
            LIMIT 1
        ];
        System.assertEquals('first_line_title', cv.Title, 'Should use first line as title when no H1');
    }

    @IsTest
    static void testEmptyRequestsList() {
        // Arrange: empty list
        List<ContentToPublicDocument.DocumentRequest> reqs = new List<ContentToPublicDocument.DocumentRequest>();

        // Act
        Test.startTest();
        List<ContentToPublicDocument.DocumentResult> results =
            ContentToPublicDocument.createPublicDocuments(reqs);
        Test.stopTest();

        // Assert
        System.assertEquals(1, results.size(), 'One error result expected');
        System.assertEquals(false, results[0].isSuccess, 'Should fail for empty requests');
        System.assertEquals('Requests cannot be empty', results[0].errorMessage, 'Should have appropriate error message');
    }

    @IsTest
    static void testNullRequest() {
        // Arrange: null in the list
        List<ContentToPublicDocument.DocumentRequest> reqs = new List<ContentToPublicDocument.DocumentRequest>();
        reqs.add(null);

        // Act
        Test.startTest();
        List<ContentToPublicDocument.DocumentResult> results =
            ContentToPublicDocument.createPublicDocuments(reqs);
        Test.stopTest();

        // Assert
        System.assertEquals(1, results.size(), 'One result expected');
        System.assertEquals(false, results[0].isSuccess, 'Should fail for null request');
        System.assert(results[0].errorMessage.contains('null'), 'Error should mention null');
    }

    @IsTest
    static void testInlineCodeFormatting() {
        // Arrange: test inline code
        ContentToPublicDocument.DocumentRequest req = new ContentToPublicDocument.DocumentRequest();
        req.content = '# Code Test\nUse the `console.log()` function';

        // Act
        Test.startTest();
        List<ContentToPublicDocument.DocumentResult> results =
            ContentToPublicDocument.createPublicDocuments(new List<ContentToPublicDocument.DocumentRequest>{ req });
        Test.stopTest();

        // Assert
        System.assertEquals(true, results[0].isSuccess, 'Expected success');
        
        ContentVersion cv = [
            SELECT Id, VersionData
            FROM ContentVersion
            ORDER BY CreatedDate DESC
            LIMIT 1
        ];
        String htmlContent = cv.VersionData.toString();
        System.assertEquals(true, htmlContent.contains('<code>'), 'Should contain code tags');
    }

    @IsTest
    static void testOrderedList() {
        // Arrange: test numbered list
        ContentToPublicDocument.DocumentRequest req = new ContentToPublicDocument.DocumentRequest();
        req.content = '# Steps\n1. First step\n2. Second step\n3. Third step';

        // Act
        Test.startTest();
        List<ContentToPublicDocument.DocumentResult> results =
            ContentToPublicDocument.createPublicDocuments(new List<ContentToPublicDocument.DocumentRequest>{ req });
        Test.stopTest();

        // Assert
        System.assertEquals(true, results[0].isSuccess, 'Expected success');
        
        ContentVersion cv = [
            SELECT Id, VersionData
            FROM ContentVersion
            ORDER BY CreatedDate DESC
            LIMIT 1
        ];
        String htmlContent = cv.VersionData.toString();
        System.assertEquals(true, htmlContent.contains('<li>'), 'Should contain list item tags');
    }
}