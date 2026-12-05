import 'package:flutter_test/flutter_test.dart';
import 'package:sanad_healthcare/core/services/drug_interaction_checker_service.dart';

void main() {
  test('OfflineDrugCatalogService.sanitizeFtsQuery strips special FTS5 operators', () {
    expect(
      OfflineDrugCatalogService.sanitizeFtsQuery('concor (5mg) - + *'),
      equals('"concor"* "5mg"*'),
    );
    expect(
      OfflineDrugCatalogService.sanitizeFtsQuery('بنادول إكسترا'),
      equals('"بنادول"* "إكسترا"*'),
    );
  });
}
