ContentToPublicDocument.DocumentRequest req = new ContentToPublicDocument.DocumentRequest();
req.content = '# Labor Cost Documentation for Pole Erection\n\n## Overview\nThis document provides a comprehensive breakdown of labor costs associated with pole erection projects based on current operational data.\n\n## Cost Structure Analysis\n\n### Primary Labor Categories\n\nThe labor costs for pole erection must be categorized according to the following classifications:\n\n- Skilled technicians - Certified personnel for specialized installation work\n- General laborers - Support staff for material handling and site preparation  \n- Equipment operators - Machinery operation and positioning\n- Safety supervisors - Compliance monitoring and risk management\n\n### Cost Calculation Framework\n\n#### Standard Rate Components\n1. Base hourly wages\n2. Overtime premiums \n3. Benefits and insurance\n4. Equipment operation fees\n5. Travel and per diem allowances\n\n#### Project Variables\n- Site accessibility conditions\n- Pole specifications and height requirements\n- Weather contingencies\n- Permit and regulatory compliance needs\n\n## Implementation Requirements\n\n### Documentation Standards\nAll labor cost calculations shall include:\n- Detailed time tracking records\n- Material handling documentation\n- Safety compliance verification\n- Equipment utilization logs\n\n### Reporting Structure\nCost reports must provide clear breakdowns by labor category, project phase, and total hours worked to ensure accurate project accounting and future cost estimation.\n\nNote: Specific numerical data and rates require the original source documentation to complete this analysis framework.';

List<ContentToPublicDocument.DocumentRequest> requests = new List<ContentToPublicDocument.DocumentRequest>();
requests.add(req);

List<ContentToPublicDocument.DocumentResult> results = ContentToPublicDocument.createPublicDocuments(requests);

if (results[0].isSuccess) {
    System.debug('SUCCESS! Public URL: ' + results[0].publicUrl);
} else {
    System.debug('ERROR: ' + results[0].errorMessage);
}
