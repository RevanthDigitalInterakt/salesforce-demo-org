public with sharing class AccountsTableController {

    public class AccountPageResult {
        @AuraEnabled public List<Account> records;
        @AuraEnabled public Integer totalCount;
        public AccountPageResult(List<Account> recs, Integer total) {
            records = recs;
            totalCount = total;
        }
    }

    /**
     * Legacy sample kept for reference
     */
    @AuraEnabled(cacheable=true)
    public static List<Account> getAccounts() {
        return [
            SELECT Name, Industry, Phone
            FROM Account
            ORDER BY Name
            LIMIT 50
        ];
    }

    @AuraEnabled(cacheable=true)
    public static AccountPageResult fetchAccounts(Integer pageSize, Integer pageNumber, String searchKey, String sortBy, String sortDirection) {
        // Defaults and guards
        Integer ps = (pageSize == null || pageSize <= 0) ? 25 : pageSize;
        Integer pn = (pageNumber == null || pageNumber <= 0) ? 1 : pageNumber;
        String sb = String.isBlank(sortBy) ? 'Name' : sortBy;
        String sd = (sortDirection != null && sortDirection.toLowerCase() == 'desc') ? 'DESC' : 'ASC';

        // Whitelist sortable fields to prevent SOQL injection via ORDER BY
        Set<String> sortable = new Set<String>{ 'Name', 'Type', 'Industry', 'CreatedDate' };
        if (!sortable.contains(sb)) {
            sb = 'Name';
        }

        // Build WHERE for simple name search
        List<String> whereClauses = new List<String>();
        if (!String.isBlank(searchKey)) {
            // escapeLike and surround with % for contains search on Name
            String likeExpr = '%' + String.escapeSingleQuotes(searchKey).replace('%', '\\%').replace('_', '\\_') + '%';
            whereClauses.add('Name LIKE :likeExpr ESCAPE \'\\\'');
        }
        String whereSoql = whereClauses.isEmpty() ? '' : ' WHERE ' + String.join(whereClauses, ' AND ');

        // Compute OFFSET
        Integer offsetRows = (pn - 1) * ps;

        // Count query
        Integer total = Database.countQuery('SELECT COUNT() FROM Account' + whereSoql);

        // Data query fields
        String baseSelect = 'SELECT Id, Name, Type, Industry, Phone, Owner.Name, CreatedDate FROM Account';
        String orderClause = ' ORDER BY ' + sb + ' ' + sd + ' NULLS LAST';
        String limitOffset = ' LIMIT :ps OFFSET :offsetRows';

        List<Account> rows = Database.query(baseSelect + whereSoql + orderClause + limitOffset);

        return new AccountPageResult(rows, total);
    }
}