public with sharing class RankCases {
    @InvocableMethod(label='Rank Cases by Priority')
    public static void rankCasesByPriority(List<String> Cases) {
        String rawOutput = Cases[0];
        List<Rank_Cases__c> casesToInsert = new List<Rank_Cases__c>();

        // Split into rows by newline
        List<String> lines = rawOutput.split('\n');

        for (String line : lines) {
            line = line.trim();

            // Skip blank, header, or separator lines
            if (String.isBlank(line) ||
                line.startsWith('| Rank') ||
                line.startsWith('|------')) {
                continue;
            }

            // Remove the first and last pipe, then split by |
            if (line.startsWith('|')) line = line.substring(1);
            if (line.endsWith('|')) line = line.substring(0, line.length() - 1);

            List<String> columns = new List<String>();
            for (String col : line.split('\\|')) {
                columns.add(col.trim());
            }

            // Expecting columns: Rank | Case Id | Problem Description | Complainant Name
            if (columns.size() >= 4) {
                Integer rankOrder;
                try {
                    rankOrder = Integer.valueOf(columns[0]);
                } catch (Exception e) {
                    // Skip if rank is not a number
                    continue;
                }

                String caseId = columns[1];
                String problemDesc = columns[2];
                String complainantName = columns[3];

                casesToInsert.add(new Rank_Cases__c(
                    Rank_Order__c = rankOrder,
                    Case_Id__c = caseId,
                    Problem_Description__c = problemDesc,
                    Name__c = complainantName
                ));
            }
        }

        if (!casesToInsert.isEmpty()) {
            // Optional: wipe old data first
            delete [SELECT Id FROM Rank_Cases__c];
            insert casesToInsert;
        }
    }
}