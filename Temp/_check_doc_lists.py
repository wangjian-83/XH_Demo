import re, glob, os

doc = open('C:/Users/Admin/Desktop/项目模块拆分_2026-12-04.md', encoding='utf-8').read()
sec = doc.split('## 六、块 18 tests')[1]
doc_tests = set(re.findall(r'`(tests/[^`]+\.gd)`', sec))
disk_tests = {p.replace(os.sep, '/') for p in glob.glob('tests/**/*.gd', recursive=True)}
print('tests doc:', len(doc_tests), 'disk:', len(disk_tests))
print('missing in doc:', sorted(disk_tests - doc_tests)[:10])
print('extra in doc:', sorted(doc_tests - disk_tests)[:10])

sec17 = doc.split('## 五、块 17 tools')[1].split('## 六、')[0]
doc_tools = set(re.findall(r'`(tools/[^`]+\.gd)`', sec17))
disk_tools = {p.replace(os.sep, '/') for p in glob.glob('tools/**/*.gd', recursive=True)}
print('tools doc:', len(doc_tools), 'disk:', len(disk_tools))
print('missing in doc:', sorted(disk_tools - doc_tools)[:10])
print('extra in doc:', sorted(doc_tools - disk_tools)[:10])
