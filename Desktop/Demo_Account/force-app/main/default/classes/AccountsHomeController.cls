public with sharing class AccountsHomeController {
    @AuraEnabled(cacheable=true)
    public static List<Account> getAccounts(Integer limitSize, Integer offsetSize, String nameFilter) {
        Integer l = (limitSize == null || limitSize <= 0) ? 50 : limitSize;
        Integer o = (offsetSize == null || offsetSize < 0) ? 0 : offsetSize;
        String likeName = '%' + (nameFilter == null ? '' : String.escapeSingleQuotes(nameFilter.trim())) + '%';

        return [
            SELECT Id, Name, AccountNumber, Phone, Type, Industry, Owner.Name
            FROM Account
            WHERE Name LIKE :likeName
            ORDER BY Name
            LIMIT :l
            OFFSET :o
        ];
    }

    @AuraEnabled(cacheable=true)
    public static Integer getAccountsCount(String nameFilter) {
        String likeName = '%' + (nameFilter == null ? '' : String.escapeSingleQuotes(nameFilter.trim())) + '%';
        return (Integer)Database.countQuery('SELECT COUNT() FROM Account WHERE Name LIKE :likeName');
    }
}