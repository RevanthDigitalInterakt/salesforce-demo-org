public class RankCases2 {
    
    public class PromptInput {
        @InvocableVariable(label='Cases')
        public String rawTable;
    }

    @InvocableMethod(label='Rank Cases from Prompt Table')
    public static void parseAndRank(List<PromptInput> inputs) {
        if (inputs == null || inputs.size() == 0) return;

        String table = inputs[0].rawTable;
        List<CaseRankInput> cases = parseTable(table);

        for (CaseRankInput c : cases) {
            System.debug('Parsed: Rank=' + c.rank + ', ID=' + c.caseId + ', Summary=' + c.summary + ', Name=' + c.name);
            // Handle updates here
        }
    }

    public class CaseRankInput {
        @InvocableVariable public String caseId;
        @InvocableVariable public String summary;
        @InvocableVariable public String name;
        @InvocableVariable public Integer rank;
    }

    private static List<CaseRankInput> parseTable(String table) {
        List<CaseRankInput> result = new List<CaseRankInput>();

        List<String> lines = table.split('\n');
        for (String line : lines) {
            line = line.trim();
            if (line.startsWith('|') && line.contains('|')) {
                List<String> cells = new List<String>();
                for (String part : line.split('\\|')) {
                    String cell = part.trim();
                    if (!String.isEmpty(cell)) {
                        cells.add(cell);
                    }
                }

                // Skip header lines
                if (cells.size() > 0 && Pattern.matches('[a-zA-Z ]+', cells[0])) continue;

                if (cells.size() >= 4) {
                    CaseRankInput input = new CaseRankInput();
                    input.rank = Integer.valueOf(cells[0]);
                    input.caseId = cells[1];
                    input.summary = cells[2];
                    input.name = cells[3];
                    result.add(input);
                }
            }
        }

        return result;
    }
}