// Iraqi school curriculum catalog (Ministry of Education) + college option.
// Subject lists follow the current study plans; the student can add/remove subjects freely.

class StageInfo {
  final String key;
  final String nameAr;
  final String nameEn;
  final List<int> grades;
  final List<(String, String, String)> branches; // key, ar, en
  const StageInfo(this.key, this.nameAr, this.nameEn, this.grades, this.branches);
}

const stages = [
  StageInfo('intermediate', 'المتوسطة', 'Intermediate', [1, 2, 3], []),
  StageInfo('preparatory', 'الإعدادية', 'Preparatory', [4, 5, 6], [
    ('sci', 'العلمي', 'Scientific'),
    ('lit', 'الأدبي', 'Literary'),
  ]),
  StageInfo('vocational', 'المهني', 'Vocational', [4, 5, 6], [
    ('ind', 'الصناعي', 'Industrial'),
    ('com', 'التجاري', 'Commercial'),
    ('agr', 'الزراعي', 'Agricultural'),
  ]),
  StageInfo('college', 'الجامعة / المعهد', 'University / Institute', [], []),
];

const gradeNamesAr = {
  1: 'الأول المتوسط',
  2: 'الثاني المتوسط',
  3: 'الثالث المتوسط',
  4: 'الرابع',
  5: 'الخامس',
  6: 'السادس',
};
const gradeNamesEn = {
  1: '1st Intermediate',
  2: '2nd Intermediate',
  3: '3rd Intermediate',
  4: '4th',
  5: '5th',
  6: '6th',
};

const _core = ['التربية الإسلامية', 'اللغة العربية', 'اللغة الإنكليزية', 'الرياضيات'];

/// Returns the default subjects for a stage/grade/branch.
List<String> subjectsFor(String stage, int grade, String branch) {
  switch (stage) {
    case 'intermediate':
      return [
        ..._core,
        'الكيمياء',
        'الفيزياء',
        'الأحياء',
        'الاجتماعيات (التاريخ)',
        'الاجتماعيات (الجغرافية)',
        if (grade < 3) 'الحاسوب',
        if (grade == 3) 'التربية الوطنية والاجتماعية',
      ];
    case 'preparatory':
      if (branch == 'sci') {
        return [
          ..._core,
          'الفيزياء',
          'الكيمياء',
          'الأحياء',
          if (grade < 6) 'الحاسوب',
        ];
      }
      return [
        ..._core,
        'التاريخ',
        'الجغرافية',
        if (grade == 4) 'الفلسفة وعلم النفس',
        if (grade == 5) 'علم الاجتماع',
        if (grade >= 5) 'الاقتصاد',
        if (grade < 6) 'الحاسوب',
      ];
    case 'vocational':
      if (branch == 'com') {
        return [
          ..._core,
          'المحاسبة',
          'إدارة الأعمال',
          'الاقتصاد',
          'الرياضيات التجارية والإحصاء',
          'الحاسوب والتطبيقات المكتبية',
          'المراسلات التجارية',
          'التدريب العملي',
        ];
      }
      if (branch == 'agr') {
        return [
          ..._core,
          'الإنتاج النباتي',
          'الإنتاج الحيواني',
          'التربة والأسمدة',
          'المكننة الزراعية',
          'وقاية النبات',
          'الكيمياء الزراعية',
          'التدريب العملي',
        ];
      }
      return [
        ..._core,
        'الفيزياء الصناعية',
        'الكيمياء الصناعية',
        'الرسم الصناعي',
        'العلوم الصناعية (الاختصاص)',
        'تكنولوجيا الاختصاص',
        'التدريب العملي (الورش)',
      ];
    default:
      return [];
  }
}

String stageLabel(String stage, int grade, String branch, {bool ar = true, String college = ''}) {
  if (stage == 'college') return college.isEmpty ? (ar ? 'الجامعة / المعهد' : 'University') : college;
  final g = (ar ? gradeNamesAr : gradeNamesEn)[grade] ?? '$grade';
  final st = stages.firstWhere((s) => s.key == stage, orElse: () => stages.first);
  if (st.branches.isEmpty) return g;
  final b = st.branches.firstWhere((x) => x.$1 == branch, orElse: () => st.branches.first);
  if (stage == 'vocational') return ar ? '$g المهني — ${b.$2}' : '$g Vocational — ${b.$3}';
  return ar ? '$g ${b.$2}' : '$g ${b.$3}';
}

/// Grades with Ministry (national) exams.
bool isMinisterial(String stage, int grade) => (stage == 'intermediate' && grade == 3) || grade == 6;
