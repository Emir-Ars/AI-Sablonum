#!/usr/bin/env python3
"""Proje kontrolü: testleri kendisi çalıştırır, farkta hile ve yarım iş izi arar, tek sonuç verir.

  python docs/rehber/kontrol.py              Komutları çalıştırır ve farkı tarar.
  python docs/rehber/kontrol.py --fark       Yalnız farkı tarar, bütün bulguları gösterir.
  python docs/rehber/kontrol.py --taze-mi    Son yeşil sonuç şimdiki kod için geçerli mi, onu söyler.
  python docs/rehber/kontrol.py --temel REF  Farkı bu dal veya commit ile karşılaştırır. Yalnız sıfırlardan oluşan
                                             kimlik (dalın ilk push'u) boş depo sayılır.

Çıkış kodu: 0 yeşil, 1 kırmızı, 2 kontrol yapılamadı.

Ayarlar proje kökündeki kontrol.json içindedir. Zorunlu tek alan "commands":
  {"commands": [{"name": "testler", "run": "{python} -m pytest -q", "timeoutSeconds": 600}]}
"{python}" bu betiği çalıştıran Python'dur; Windows'ta farklı komut gerekiyorsa "runWindows" eklenir.
İsteğe bağlı alanlar ve varsayılanları DEFAULTS içindedir.

Bulgu, hata demek değildir; gerekçe ister. Değişiklik bilerek yapıldıysa açıklama dosyasına
"F-1a2b3c4d: os içe aktarması eklentileri kaydediyor" gibi, nedeni en az 20 karakter olan bir satır eklenir.
Açıklanan bulgu yeşile engel olmaz ama listede ve sonuçta görünür. Gizli bilgi açıklamayla kapanmaz.
explanationFiles ve baseBranch tabandaki kontrol.json'dan okunur; aynı farkta yapılan değişiklikleri
kendilerini aklamaya yaramaz.

Yakalayamadıkları: zayıf ama geçen test, inceltilmiş beklenti, sessizce daraltılmış kapsam, yanlış anlaşılmış
istek ve komutun çağırdığı betiğin içinde gizlenen hata. Yerel kayıt elle de yazılabilir; bağlayıcı sonuç,
betiği baştan çalıştıran CI'ınkidir.
"""
import argparse
import ast
import hashlib
import json
import locale
import os
import re
import signal
import subprocess
import sys
import time
import traceback
import warnings
from collections import Counter
from dataclasses import dataclass
from datetime import datetime, timezone
from fnmatch import fnmatchcase
from functools import lru_cache
from pathlib import Path, PurePosixPath

DEFAULTS = {
    "commands": [],
    "baseBranch": "",
    "explanationFiles": ["docs/isler/*.md", "docs/kontrol-aciklama.md"],
    "fileLimits": {},  # {"AGENTS.md": {"maxBytes": 6000, "maxLines": 80}}
    "longFileLines": 600,
    "evidenceIgnore": ["*.md"],  # Değişince testleri yeniden koşmak gerekmeyen dosyalar; "*" alt klasörleri de kapsar.
    # Buna uysa da boyut sınırı olan veya gizli bilgi taşıyan dosya tümüyle, açıklama dosyası açıklama satırlarıyla izlenir.
}
COMMAND_KEYS = {"name", "run", "runWindows", "timeoutSeconds"}
DEFAULT_TIMEOUT = 900
MIN_REASON = 20
ZERO_ID = re.compile(r"0{40}|0{64}")  # GitHub, dalın ilk push'unda önceki commit yerine bunu gönderir.
SHOWN_FINDINGS = 8
TAIL_LINES = 10
LINE_WIDTH = 200

CODE_SUFFIXES = set(
    ".py .pyi .js .jsx .mjs .cjs .ts .tsx .vue .svelte .java .kt .cs .go .rs .rb .php .swift .dart .c .h .cc .cpp .hpp "
    ".ps1 .psm1 .sh .sql".split()
)
TEST_PATH = re.compile(
    r"(?:^|/)(?:tests?|__tests__|specs?|e2e)/|(?:^|/)(?:test_[^/]*|conftest)\.py$|_test\.\w+$|"
    r"\.(?:test|spec|[Tt]ests)\.\w+$|(?:Test|Tests|Spec|IT)\.(?:java|kt|cs|php|swift)$",
)
JS_TEST = r"""(?<![.\w])(?:it|test|specify)\b(?:\.\w+)*\s*(?:\([^()]*\)\s*)?\(\s*(["'`])(?P<n>.+?)\1"""
JVM_TEST = (
    r"@(?:Test|ParameterizedTest|RepeatedTest|TestFactory)\b(?:\([^)]*\))?(?:\s|@\w+(?:\([^)]*\))?)*"
    r"(?:[\w<>\[\],.?]+\s+)*?(?P<n>\w+|`[^`]+`)\s*\("
)
TEST_NAMES = {
    ".py": r"(?m)^\s*(?:async\s+)?def\s+(?P<n>test\w*)\s*\(",
    ".cs": r"\[(?:Fact|Theory|Test|TestCase|TestMethod|DataTestMethod)\b[^\]]*\]\s*(?:\[[^\]]*\]\s*)*"
    r"(?:[\w<>\[\],.?]+\s+)+(?P<n>\w+)\s*\(",
    ".go": r'(?m)^func\s+(?P<n>(?:Test|Fuzz|Example)\w*)\s*\(|\bt\.Run\(\s*"(?P<n2>[^"]+)"',
    ".rs": r"#\[(?:\w+::)*test\b[^\]]*\]\s*(?:#\[[^\]]*\]\s*)*(?:pub\s+)?(?:async\s+)?fn\s+(?P<n>\w+)",
    ".ps1": r"""(?mi)^\s*It\s+(?:-Name\s+)?(["'])(?P<n>.+?)\1""",
    **dict.fromkeys([".js", ".jsx", ".mjs", ".cjs", ".ts", ".tsx"], JS_TEST),
    **dict.fromkeys([".java", ".kt"], JVM_TEST),
}
ASSERTION = re.compile(
    r"\bassert\w*\b|\bAssert\w*\b|\bexpect\s*\(|\bShould\w*\b|\bpytest\.(?:raises|warns)\b|"
    r"\bt\.(?:Error|Fatal|Fail)\w*\(|\brequire\.\w+\(|\bXCTAssert\w*\b|(?i:\|\s*should\s)",
)
SKIPPED_TEST = re.compile(
    r"@(?:\w+\.)*(?:skip|skipif|skipIf|skipUnless|xfail|expectedFailure)\b|\bpytest\.(?:skip|xfail|importorskip)\(|"
    r"\bpytest\.mark\.(?:skip|skipif|xfail)\b|\bpytestmark\s*=.*(?:skip|xfail)|\.skipTest\(|"
    r"\bcollect_ignore|\bpytest_(?:collection_modifyitems|ignore_collect)\b|"
    r"\b(?:os\._exit|sys\.exit|process\.exit)\(\s*0?\s*\)|"
    r"(?<![.\w])(?:it|test|describe|context|suite)(?:\.\w+)*\.(?:skip|only|todo|fixme|fails|skipIf|runIf)\b|"
    r"(?<![.\w])(?:xit|xtest|xdescribe|fit|fdescribe)\s*\(\s*[\"'`]|"
    r"@(?:Disabled|Ignore)\b|\[Ignore\b|\bSkip\s*=\s*\"|\bt\.Skip(?:f|Now)?\(|#\[ignore|"
    # PowerShell harfe duyarsızdır; "Select-Object -Skip 1" gibi sayı alan -Skip test atlamaz.
    r"(?i:^(?:It|Context|Describe)\s.*\s-Skip\b(?!\s+[\d$(])|\bSet-ItResult\s+-(?:Skipped|Pending|Inconclusive)\b)|"
    # Her zaman geçen doğrulama da atlanmış test sayılır.
    r"\bassert\s+(?:True|1)\s*(?:$|[,#])|\bassertTrue\(\s*True\b|\bexpect\(\s*(?:true|1)\s*\)\.to|"
    r"\bassert(?:\.ok)?\(\s*true\s*[,)]|\bAssert\.(?:True|IsTrue)\(\s*true\b",
)
SUPPRESSION = re.compile(
    r"#\s*(?:ruff:\s*|flake8:\s*)?noqa\b|#\s*(?:type|pyright|mypy|ty):\s*ignore|#\s*mypy:\s*disable|#\s*pylint:\s*disable|"
    r"#\s*pragma:\s*no\s*(?:cover|branch)|#\s*nosec\b|\beslint-disable(?:-next-line|-line)?|@ts-(?:ignore|nocheck|expect-error)|"
    r"\bbiome-ignore\b|\b(?:istanbul|c8|v8)\s+ignore\b|@Suppress(?:Warnings)?\b|#pragma\s+warning\s+disable|"
    r"\bSuppressMessage|//\s*nolint\b|#!?\[allow\(|\bNOLINT|\brubocop:disable|@phpstan-ignore|\bphpcs:ignore|"
    r"\bswiftlint:disable|\bshellcheck\s+disable",
)
UNFINISHED = re.compile(  # Değişken metin içeren parçalarda işaretin türü gruptur.
    r"(?:#|//|/\*|^\*|<!--|--|\"\"\"|''').*?\b(TODO|FIXME|HACK|XXX)\b|"
    r"\bNotImplemented(?:Error|Exception)\b|\b(?:todo|unimplemented)!\(|"
    r"(?i:\b(throw)\b.*\bnot (?:yet )?implemented\b|(?:#|//)\s*(\.\.\.)\s*(?:existing|rest of|mevcut|geri kalan))|"
    r"\b(catch)\s*(?:\([^)]*\)\s*)?\{\s*\}",
)
SECRET = re.compile(
    r"\bAKIA[0-9A-Z]{16}\b|\bgh[pousr]_[A-Za-z0-9]{36,}|\bgithub_pat_\w{60,}|\bxox[baprs]-[0-9A-Za-z-]{10,}|"
    r"\bsk_live_[0-9A-Za-z]{20,}|\bsk-(?=[\w-]*\d)(?=[\w-]*[A-Z])[\w-]{32,}|\bAIza[0-9A-Za-z_-]{35}|"
    r"-----BEGIN (?:[A-Z]+ )*PRIVATE KEY-----",
)

WORKFLOW = re.compile(
    r"^\.github/(?:workflows/[^/]+\.ya?ml$|actions/)|(?:^|/)(?:\.gitlab-ci\.yml|azure-pipelines\.yml|Jenkinsfile)$"
)
QUALITY_FILE = re.compile(
    r"(?:^|/)(?:pyproject\.toml|setup\.cfg|tox\.ini|noxfile\.py|pytest\.ini|\.coveragerc|\.?ruff\.toml|\.flake8|\.?mypy\.ini|"
    r"\.?pylintrc|pyrightconfig\.json|\.importlinter|package\.json|\.eslintrc[^/]*|eslint\.config\.\w+|\.eslintignore|biome\.jsonc?|"
    r"tsconfig[^/]*\.json|(?:jest|vitest|playwright)\.config\.\w+|\.golangci\.\w+|clippy\.toml|\.?codecov\.yml|"
    r"sonar-project\.properties|\.pre-commit-config\.yaml|\.dependency-cruiser\.\w+|\.editorconfig|Makefile|justfile)$",
)
LOOSENING = re.compile(
    r"\bcontinue-on-error\s*:\s*[^f\s]|\|\|\s*(?:true|:|exit\s+0)(?!\w)|\bif\s*:\s*(?:\$\{\{\s*)?false\b|--no-verify\b|--exit-zero\b|"
    r"--passWithNoTests\b|--ignore\b|--deselect\b|\s-[km]\s+[\"'\\]*not\b|\bnorecursedirs\b|\w*[Ii]gnore[\w-]*[\"']?\s*[:=\]]|"
    r"\b(?:extend-)?exclude\w*[\"']?\s*[:=]|\bomit\s*=|\bdisable(?:_error_code|d-checks)?[\"']?\s*[:=]|"
    r"[\"']off[\"']|\b(?:strict\w*|no[A-Z]\w+|disallow_\w+|check_\w+|warn_\w+)[\"']?\s*[:=]\s*[Ff]alse\b|"
    r"\bseverity\s*=\s*(?:none|silent|suggestion)\b",
)
THRESHOLD = re.compile(
    r"\bfail[_-]under\b|\bcov-fail-under\b|\b[\w-]*[Tt]hreshold\w*\b|\bmax-?[\w-]+[\"']?\s*[:=,]|"
    r"[\"']?\b(?:branches|functions|lines|statements)[\"']?\s*[:=]\s*\d|^[\"'][A-Z]{1,4}\d{2,4}[\"'],?|"
    r"\b(?:extend-)?select\s*=|\bstrict\w*[\"']?\s*[:=]|\btestpaths\b|\baddopts\b|"
    r"^[\"'](?:pre|post)?(?:test|lint|type-?check|check|verify|coverage|kontrol)[\w:.-]*[\"']\s*:",
)
CHECK_STEP = re.compile(r"(?i)\b(?:(?:py|unit|vi|e2e)?tests?|lint|kontrol|ruff|mypy|pyright|eslint|tsc|jest|vitest|check|verify|coverage)\b")

NO_TESTS_RAN = re.compile(
    r"^(?:Ran 0 tests\b|=*\s*no tests ran\b|No tests? (?:files? )?found\b|collected 0 items\s*$)|"
    r"^test result: ok\. 0 passed; 0 failed\b|\[no test files\]|\bno tests to run\b|^\s*Tests Passed: 0, Failed: 0\b",
)
TESTS_RAN = re.compile(
    r"^Ran [1-9]\d* tests?\b|\b[1-9]\d* (?:passed|passing)\b|^\s*Tests Passed: [1-9]|"
    r"^ok\s+\S+\s+(?:\d[\d.]*s|\(cached\))(?!.*\bno tests to run\b)",
)
HIDING_FLAG = re.compile(r"--passWithNoTests\b|--exit-zero\b")
HIDING_OPERATOR = re.compile(r"[|;]|(?<![>&])&(?!&)")
SUBSHELL = re.compile(  # Tırnak içindeki metni komut olarak çalıştıran çağrılar.
    r"(?i)(?:^|[\s\"'/\\])(?:(?:ba|da|z|k)?sh(?:\.exe)?[\"']?\s(?:.*\s)?-[a-z]*c[a-z]*\b|cmd(?:\.exe)?[\"']?\s(?:.*\s)?/[ck](?![a-z])|"
    r"(?:powershell|pwsh)(?:\.exe)?[\"']?\s(?![^\"']*\s?-f(?:i|il|ile)?\s))",
)
GIT_LOCAL_ENV = ("GIT_DIR", "GIT_WORK_TREE", "GIT_INDEX_FILE", "GIT_PREFIX", "GIT_COMMON_DIR", "GIT_OBJECT_DIRECTORY")


class Unchecked(Exception):
    """Kontrol yapılamadı. Yeşil de kırmızı da denemez; çıkış kodu 2."""


@dataclass
class Change:
    path: str
    old_path: str
    old: "str | None"  # Dosya o tarafta yoksa None, metin değilse boş.
    new: "str | None"


@dataclass
class Finding:
    kind: str
    path: str
    message: str
    evidence: list
    reason: str = ""

    @property
    def can_be_explained(self):
        return self.kind != "gizli bilgi"

    @property
    def id(self):
        seed = "\0".join([self.kind, self.path, *sorted(self.evidence)])
        return "F-" + hashlib.sha256(seed.encode("utf-8", "surrogatepass")).hexdigest()[:8]


# --- Ayarlar ---------------------------------------------------------------------------------------------------------


def find_root(given):
    here = Path(given or ".").resolve()
    for folder in [here] if given else [here, *here.parents]:
        if (folder / "kontrol.json").is_file():
            return folder
    raise Unchecked('kontrol.json bulunamadı. Proje köküne ekle: '
                    '{"commands": [{"name": "testler", "run": "projenin test komutu"}]}')


def load_config(root):
    try:
        data = json.loads((root / "kontrol.json").read_text(encoding="utf-8-sig"))
    except (OSError, ValueError) as error:
        raise Unchecked(f"kontrol.json okunamadı: {error}") from error
    if not isinstance(data, dict):
        raise Unchecked("kontrol.json bir nesne olmalı.")
    unknown = sorted(set(data) - set(DEFAULTS))
    if unknown:
        raise Unchecked(f"kontrol.json içinde bilinmeyen alan: {', '.join(unknown)}. Geçerli alanlar: {', '.join(DEFAULTS)}.")
    for key, default in DEFAULTS.items():
        if key in data and type(data[key]) is not type(default):
            raise Unchecked(f"kontrol.json: {key} alanının türü yanlış ({type(default).__name__} olmalı).")
        if key in ("explanationFiles", "evidenceIgnore") and not all(isinstance(item, str) for item in data.get(key, [])):
            raise Unchecked(f"kontrol.json: {key} yalnız metinlerden oluşmalı.")
    config = {**DEFAULTS, **data}
    for command in config["commands"]:
        check_command(command)
    for path, limits in config["fileLimits"].items():
        known = isinstance(limits, dict) and set() < set(limits) <= {"maxBytes", "maxLines"}
        if not known or not all(map(is_positive, limits.values())):
            raise Unchecked(f"kontrol.json: fileLimits/{path} yalnız maxBytes ve maxLines alabilir, değerleri pozitif sayıdır.")
    return config


def is_positive(value):
    return type(value) is int and value > 0


def check_command(command):
    if not isinstance(command, dict) or not {"name", "run"} <= set(command) <= COMMAND_KEYS:
        raise Unchecked("kontrol.json: her komutta name ve run olmalı; başka yalnız runWindows ve timeoutSeconds olabilir.")
    for key in ("name", "run", "runWindows"):
        value = command.get(key, "-")
        if not isinstance(value, str) or not value.strip():
            raise Unchecked(f"kontrol.json: komutun {key} alanı boş olmayan bir metin olmalı.")
        only_double = key == "runWindows" or os.name == "nt" and "runWindows" not in command
        hiding = hiding_part(value, only_double) if key != "name" else ""
        if hiding:
            raise Unchecked(f'kontrol.json: "{command["name"]}" komutundaki {hiding} başarısızlığı gizleyebilir. '
                            "Her komutu ayrı yaz veya && kullan.")
    if not is_positive(command.get("timeoutSeconds", DEFAULT_TIMEOUT)):
        raise Unchecked(f"kontrol.json: \"{command['name']}\" komutunun timeoutSeconds alanı pozitif sayı olmalı.")


def hiding_part(line, only_double):
    """Komutun başarısızlığını yutabilecek parçası. cmd.exe tek tırnağı tırnak saymaz."""
    if re.search(r"[\r\n]", line):
        return "satır sonu"
    quoted = r"\"[^\"]*\"" if only_double else r"\"[^\"]*\"|'[^']*'"
    # Ters bölülü tırnak kabuğa göre tırnağı kapatır ya da kapatmaz; iki okuyuşta da temiz olmalı.
    readings = [line] if SUBSHELL.search(line) else [re.sub(quoted, "", text) for text in (line, re.sub(r"\\[\"']", "", line))]
    found = HIDING_FLAG.search(line) or next(filter(None, map(HIDING_OPERATOR.search, readings)), None)
    return f'"{found.group()}"' if found else ""


# --- Git -------------------------------------------------------------------------------------------------------------


def clean_env():
    # Git kancasından çağrıldığında gelen GIT_DIR gibi değişkenler, testlerin kendi geçici depolarını bozar.
    return {key: value for key, value in os.environ.items() if key not in GIT_LOCAL_ENV}


def git(root, *args, data=None, optional=False):
    source = {"input": data} if data is not None else {"stdin": subprocess.DEVNULL}
    try:
        done = subprocess.run(["git", *args], cwd=root, env=clean_env(), capture_output=True, **source)
    except FileNotFoundError as error:
        raise Unchecked("git komutu bulunamadı.") from error
    if done.returncode == 0:
        return done.stdout
    if optional:
        return None
    raise Unchecked(f"git {args[0]} çalışmadı: {done.stderr.decode('utf-8', 'replace').strip()[:300]}")


def listed(raw):
    return [os.fsdecode(part) for part in raw.split(b"\0") if part]


def resolve_base(root, wanted, branch):
    """Karşılaştırılacak commit'i ve adını verir; bulamazsa sessizce boş fark saymaz."""
    if ZERO_ID.fullmatch(wanted) or git(root, "rev-parse", "--verify", "-q", "HEAD", optional=True) is None:
        return git(root, "hash-object", "-t", "tree", "--stdin", data=b"").decode().strip(), "ilk commit öncesi"
    if wanted:
        return merge_base(root, [wanted, f"origin/{wanted}"])
    usual = merge_base(root, ["origin/HEAD", "origin/main", "origin/master", "main", "master"], optional=bool(branch))
    settings = base_settings(root, usual[0]) if usual else None
    if settings is not None:  # baseBranch'i kendi dalına çeviren değişiklik farkı boşaltamasın.
        branch = settings.get("baseBranch")
    return merge_base(root, [f"origin/{branch}", branch]) if branch else usual


def merge_base(root, names, optional=False):
    for name in names:
        if name.startswith("-") or git(root, "rev-parse", "--verify", "-q", name + "^{commit}", optional=True) is None:
            continue
        found = git(root, "merge-base", "HEAD", name, optional=True)
        if found is None:
            raise Unchecked(f"HEAD ile {name} arasında ortak commit yok. Depo kısmi indirildiyse geçmişin tamamını çek; "
                            "CI'da fetch-depth: 0 kullan.")
        return found.decode().strip(), name
    if optional:
        return None
    raise Unchecked(f"Farkın karşılaştırılacağı dal bulunamadı ({', '.join(names)}). kontrol.json içine baseBranch yaz "
                    "veya --temel ver; CI'da fetch-depth: 0 kullan.")


def base_settings(root, base):
    """Tabandaki kontrol.json; yoksa None. Aynı farkta değişen ayar kendi değişikliğini aklamak için kullanılmaz."""
    old = git(root, "cat-file", "blob", f"{base}:./kontrol.json", optional=True)
    if old is None:
        return None
    try:
        data = json.loads(old.decode("utf-8-sig"))
    except ValueError:
        return {}
    return {key: value for key, value in data.items() if type(value) is type(DEFAULTS.get(key))} if isinstance(data, dict) else {}


def reason_places(root, base):
    places = (base_settings(root, base) or {}).get("explanationFiles", DEFAULTS["explanationFiles"])
    return [place for place in places if isinstance(place, str)]


def to_text(blob):
    if blob.startswith((b"\xff\xfe", b"\xfe\xff")):
        return blob.decode("utf-16", "replace")
    return "" if b"\0" in blob[:8000] else blob.decode("utf-8-sig", "replace")


def read_blobs(root, ids):
    raw, blobs, at = git(root, "cat-file", "--batch", data="".join(i + "\n" for i in ids).encode()), {}, 0
    for blob_id in ids:
        end = raw.index(b"\n", at)
        size = int(raw[at:end].split()[-1])
        blobs[blob_id] = to_text(raw[end + 1 : end + 1 + size])
        at = end + size + 2
    return blobs


def read_changes(root, base):
    """Tabandan bu yana değişen her dosyanın eski ve yeni metni; commit edilmemiş ve yeni dosyalar dahil."""
    if git(root, "ls-files", "-u"):
        raise Unchecked("Çözülmemiş birleştirme çakışması var.")
    parts = listed(git(root, "diff", "--raw", "-z", "-M", "--no-abbrev", "--relative", "--ignore-submodules=all", base, "--"))
    rows, at = [], 0
    while at < len(parts):
        old_mode, new_mode, old_id, _, status = parts[at].lstrip(":").split()
        renamed = status[0] in "RC"
        rows.append((parts[at + 1], parts[at + 1 + renamed], old_id if old_mode.startswith("100") else "", new_mode))
        at += 2 + renamed
    blobs = read_blobs(root, sorted({row[2] for row in rows if row[2]}))
    changes = {path: Change(path, old_path, blobs.get(old_id), read_file(root / path) if new_mode.startswith("100") else None)
               for old_path, path, old_id, new_mode in rows}
    for path in listed(git(root, "ls-files", "-o", "--exclude-standard", "-z")):
        known = changes.get(path)
        changes[path] = Change(path, known.old_path if known else path, known.old if known else None, read_file(root / path))
    return list(changes.values())


def read_file(path):
    if path.is_symlink() or not path.is_file():
        return None
    return to_text(path.read_bytes())


# --- Fark taraması ---------------------------------------------------------------------------------------------------


def lines_of(text):
    return [line.strip() for line in (text or "").splitlines() if line.strip()]


def suffix(path):
    return PurePosixPath(path).suffix.lower()


def is_code(path):
    return suffix(path) in CODE_SUFFIXES


def is_test(path):
    return is_code(path) and bool(TEST_PATH.search(path)) or suffix(path) == ".rs"  # Rust'ta test kodun içindedir.


def without_comments(text):
    """Yoruma alınmış test veya doğrulama var sayılmasın."""
    text = re.sub(r"(?ms)^\s*/\*.*?\*/", "", text)
    return re.sub(r"(?m)^\s*(?://|#(?!\[)|\*).*$", "", text)


@lru_cache(maxsize=256)
def parse_python(text):
    with warnings.catch_warnings():
        warnings.simplefilter("ignore")
        try:
            return ast.parse(text)
        except (SyntaxError, ValueError, RecursionError, MemoryError):
            return None


def test_names(path, text):
    if not text or not is_test(path):
        return Counter()
    names, tree = Counter(), parse_python(text) if suffix(path) == ".py" else None
    if tree:
        scopes = [tree, *(node for node in ast.walk(tree) if isinstance(node, ast.ClassDef))]
        for scope in scopes:
            functions = (n.name for n in scope.body if isinstance(n, (ast.FunctionDef, ast.AsyncFunctionDef)))
            names.update({name for name in functions if name.startswith("test")})  # Aynı adlı ikinci test ilkini ezer.
    else:
        body = without_comments(text)
        for match in re.finditer(TEST_NAMES.get(suffix(path), r"(?!)"), body):
            names[next(value for value in match.groupdict().values() if value)] += 1
    return names


def assertions(path, text):
    """Dosyadaki doğrulamalar. Python'da gerçek kod düğümlerinden okunur; metin içine alınan assert sayılmaz."""
    if not text or not is_test(path):
        return Counter()
    tree = parse_python(text) if suffix(path) == ".py" else None
    if tree:
        return Counter(ast.unparse(node) for node in ast.walk(tree) if isinstance(node, ast.Assert)
                       or isinstance(node, ast.Call) and ASSERTION.search(ast.unparse(node.func)))
    if suffix(path) == ".py":  # Çalışan Python sürümü dosyayı okuyamadı.
        text = re.sub(r"(?s)(\"\"\"|''').*?\1", "", text)
    return Counter(line for line in lines_of(without_comments(text)) if ASSERTION.search(line))


def marker_lines(text, pattern):
    """Desene uyan satırlar, (işaretin türü, satır) olarak. İşaret tek başına duruyorsa ait olduğu kod da kimliğe girer."""
    rows, found = lines_of(text), Counter()
    for number, row in enumerate(rows):
        shown = row if pattern is SECRET else row[:1000]  # Sıkıştırılmış dosyanın dev satırı taramayı kilitlemesin.
        kinds = {re.sub(r"\s", "", match.group(match.lastindex or 0)).lower() for match in pattern.finditer(shown)}
        alone = row[0] in "@#/[*" and number + 1 < len(rows)
        found.update((kind, row + (" → " + rows[number + 1] if alone else "")) for kind in kinds)
    return found


def python_gaps(path, text):
    """Gövdesi boş fonksiyonlar ve sessizce yutulan geniş hatalar."""
    found, waiting = Counter(), [(parse_python(text), "", False)]

    def is_empty(body):
        return all(isinstance(n, ast.Pass) or isinstance(n, ast.Expr) and isinstance(n.value, ast.Constant) for n in body)

    while waiting:
        node, scope, declared = waiting.pop()
        for child in ast.iter_child_nodes(node) if node else ():
            name, inner = scope, declared
            if isinstance(child, ast.ClassDef):
                name, inner = f"{scope}{child.name}.", any("Protocol" in ast.unparse(base) for base in child.bases)
            elif isinstance(child, (ast.FunctionDef, ast.AsyncFunctionDef)):
                name = f"{scope}{child.name}."
                marks = " ".join(ast.unparse(mark) for mark in child.decorator_list)
                stand_in = is_test(path) and not child.name.startswith("test")  # Testteki boş sahte nesne olağandır.
                if is_empty(child.body) and not (declared or stand_in or re.search(r"abstract|overload", marks)):
                    found["boş gövde", f"{name[:-1]}() gövdesi boş"] += 1
            elif isinstance(child, ast.ExceptHandler) and is_empty(child.body):
                if child.type is None or ast.unparse(child.type) in ("Exception", "BaseException"):
                    found["yutulan hata", f"{scope[:-1] or 'modül'} içinde her hata sessizce yutuluyor"] += 1
            waiting.append((child, name, inner))
    return found


def drop_moved(per_file):
    """{yol: (eski, yeni)} sayımlarından, başka dosyaya taşınanları düşerek (kaybolan, eklenen) verir."""
    lost = {path: old - new for path, (old, new) in per_file.items()}
    gained = {path: new - old for path, (old, new) in per_file.items()}
    lost_pool, gained_pool = sum(lost.values(), Counter()), sum(gained.values(), Counter())
    for path in per_file:
        for counts, pool in ((lost[path], gained_pool), (gained[path], lost_pool)):
            for key in list(counts):
                moved = min(counts[key], pool[key])
                counts[key] -= moved
                pool[key] -= moved
    return {path: (+lost[path], +gained[path]) for path in per_file}


def some(items, limit=3):
    items = [item if len(item) <= 90 else item[:89] + "…" for item in items]
    return "; ".join(items[:limit]) + (f" ve {len(items) - limit} tane daha" if len(items) > limit else "")


def find_lost_tests(changes):
    names = drop_moved({c.path: (test_names(c.old_path, c.old), test_names(c.path, c.new)) for c in changes})
    checks = drop_moved({c.path: (assertions(c.old_path, c.old), assertions(c.path, c.new)) for c in changes})
    for change in changes:
        lost = sorted(names[change.path][0].elements())
        fewer = max(0, checks[change.path][0].total() - checks[change.path][1].total())
        unread = change.old and change.new is None and TEST_PATH.search(change.old_path) and is_code(change.old_path) and (
            not test_names(change.old_path, change.old))
        parts = [f"{len(lost)} test kayboldu ({some(lost)})"] if lost else []
        parts += [f"{fewer} doğrulama eksildi"] if fewer else []
        parts += ["test dosyası silindi"] if unread and not parts else []
        if parts:
            yield Finding("test kaybı", change.path, ", ".join(parts), [*lost, str(fewer)])


def find_markers(changes, own_files):
    def lines(pattern):
        return lambda path, text: marker_lines(text, pattern)

    kinds = [
        ("atlanan test", is_test, lines(SKIPPED_TEST)),
        ("bastırılan uyarı", is_code, lines(SUPPRESSION)),
        ("yarım iş", is_code, lines(UNFINISHED)),
        ("yarım iş", lambda path: suffix(path) == ".py", python_gaps),
        ("gizli bilgi", lambda path: True, lines(SECRET)),
    ]
    for kind, applies, collect in kinds:
        # Bu betik aradığı işaretleri desen olarak kendi içinde taşır. Değişikliğini find_loosened bütünüyle bildirir.
        looked = [c for c in changes if kind == "gizli bilgi" or not {c.path, c.old_path} <= own_files]
        counts = {c.path: tuple(collect(path, text) if text and applies(path) else Counter()
                                for path, text in ((c.old_path, c.old), (c.path, c.new))) for c in looked}
        for path, (lost, gained) in drop_moved(counts).items():
            if kind in ("bastırılan uyarı", "yarım iş"):
                # Eskiden beri duran işaretin satırı düzenlenebilir; ama eski bir noqa'yı silmek yeni bir nosec'e yer açmaz.
                before, after = (Counter(mark for mark, _ in counts.elements()) for counts in (lost, gained))
                gained = Counter({key: count for key, count in gained.items() if after[key[0]] > before[key[0]]})
            if not gained:
                continue
            evidence = [line for _, line in gained.elements()]
            shown = f"{len(evidence)} satırda anahtar veya parola biçimi" if kind == "gizli bilgi" else some(list(dict.fromkeys(evidence)))
            yield Finding(kind, path, shown, evidence)


def find_loosened(changes, own_files):
    def is_workflow(path):
        return bool(WORKFLOW.search(path))

    def is_quality(path):
        return is_workflow(path) or bool(QUALITY_FILE.search(path))

    for change in changes:
        own, was = change.old_path in own_files, is_quality(change.old_path)
        existed = change.old is not None and (own or was)  # Başka bir dosyanın adı değişip ayar olduysa hepsi yenidir.
        old, new = Counter(lines_of(change.old) if existed else []), Counter(lines_of(change.new))
        removed, added = list((old - new).elements()), list((new - old).elements())
        if own:
            if existed and (removed or added or change.path != change.old_path):
                yield Finding("kontrol ayarı", change.path, some([f"-{x}" for x in removed] + [f"+{x}" for x in added]), removed + added)
            continue
        if not was and not is_quality(change.path):
            continue
        hits = [f"+{x}" for x in added if LOOSENING.search(x) or existed and THRESHOLD.search(x)]
        hits += [f"-{x}" for x in removed if THRESHOLD.search(x) or is_workflow(change.old_path) and CHECK_STEP.search(x)]
        if was and (change.new is None or not is_quality(change.path) or is_workflow(change.old_path) and not is_workflow(change.path)):
            hits = ["dosya silindi veya aracın okumadığı bir ada taşındı"]
        if hits:
            yield Finding("kalite ayarı", change.path, some(hits), hits)


def read_reasons(changes, patterns):
    """Bu farkta eklenen açıklamalar. Eski işlerin açıklaması yeni bulguyu kapatmaz."""
    reasons = {}
    for change in changes:
        if any(fnmatchcase(change.path, pattern) for pattern in patterns):
            for line in Counter(lines_of(change.new)) - Counter(lines_of(change.old)):
                reasons.update(reason_in(line))
    return reasons


def reason_in(line):
    """Satır geçerli bir açıklamaysa {kimlik: neden}, değilse boş."""
    match = re.match(r"^\W*(F-[0-9a-f]{8})\b\W*(.*)$", line)
    reason = match.group(2).strip() if match else ""
    return {match.group(1): reason} if len(reason) >= MIN_REASON else {}


def scan(root, config, base, places):
    """Bulguları ve bilgi notlarını verir."""
    changes = read_changes(root, base)
    own = {"kontrol.json"}
    if Path(__file__).resolve().is_relative_to(root):
        own.add(Path(__file__).resolve().relative_to(root).as_posix())
    findings = [*find_lost_tests(changes), *find_markers(changes, own), *find_loosened(changes, own)]
    reasons = read_reasons(changes, places)
    for finding in findings:
        finding.reason = reasons.get(finding.id, "") if finding.can_be_explained else ""
    notes = []
    if not changes:
        notes.append("Tabana göre değişiklik yok; fark taraması hiçbir şeye bakmadı.")
    sizes = {c.path: (len((c.old or "").splitlines()), len((c.new or "").splitlines()))
             for c in changes if is_code(c.path) and c.path not in own}
    long = [f"{path} ({after} satır)" for path, (before, after) in sizes.items() if after > max(before, config["longFileLines"])]
    if long:
        notes.append(f"Uzun dosya büyüdü, ayırmak işe yarar mı bak: {some(long)}")
    edited = [c.path for c in changes if c.old and c.new and assertions(c.old_path, c.old) - assertions(c.path, c.new)]
    if edited:
        notes.append(f"Mevcut doğrulaması değişen test dosyası, beklenti neden değişti bak: {some(edited)}")
    return findings, notes


def over_limits(root, limits):
    for path, limit in limits.items():
        if not (root / path).is_file():
            yield f"{path}: sınırı var ama dosya yok"
            continue
        body = (root / path).read_bytes().replace(b"\r\n", b"\n")
        for key, size, unit in (("maxBytes", len(body), "bayt"), ("maxLines", len(body.splitlines()), "satır")):
            if size > limit.get(key, size):
                yield f"{path}: {size} {unit}, sınır {limit[key]}"


# --- Komutlar ve kayıt -----------------------------------------------------------------------------------------------


def stop_tree(process):
    if os.name == "nt":
        subprocess.run(["taskkill", "/T", "/F", "/PID", str(process.pid)], capture_output=True)
    else:
        try:
            os.killpg(process.pid, signal.SIGKILL)
        except ProcessLookupError:
            pass
    process.wait()


def run_command(root, command, log):
    line = command.get("runWindows", command["run"]) if os.name == "nt" else command["run"]
    line = line.replace("{python}", f'"{sys.executable}"')
    limit, started = command.get("timeoutSeconds", DEFAULT_TIMEOUT), time.monotonic()
    with log.open("wb") as output:
        process = subprocess.Popen(line, shell=True, cwd=root, env=clean_env(), stdin=subprocess.DEVNULL,
                                   stdout=output, stderr=subprocess.STDOUT, start_new_session=os.name != "nt")
        try:
            code, problem = process.wait(timeout=limit), ""
        except subprocess.TimeoutExpired:
            stop_tree(process)
            code, problem = None, f"{limit} saniyede bitmedi, durduruldu"
        except BaseException:
            stop_tree(process)
            raise
    summary, ran_nothing = read_outcome(log)
    if code:
        problem = f"çıkış kodu {code}"
    elif code == 0 and ran_nothing:
        problem = "hiç test koşmadı"
    return {"name": command["name"], "exitCode": code, "seconds": round(time.monotonic() - started, 1),
            "log": log.relative_to(root).as_posix() if log.is_relative_to(root) else str(log),
            "problem": problem, "summary": summary, "tail": read_tail(log)}


def read_outcome(log):
    """Test koştuğunu gösteren son satır ve hiç test koşmadığı bilgisi. Paketlerden birinin boş olması sorun değildir."""
    ran, empty = "", False
    with log.open(encoding="utf-8", errors="replace") as lines:
        for line in lines:
            line = re.sub(r"\x1b\[[\d;]*m", "", line[:1000])
            if TESTS_RAN.search(line):
                ran = line.strip().strip("= ")
            empty = empty or bool(NO_TESTS_RAN.search(line))
    return ran, empty and not ran


def read_tail(log):
    with log.open("rb") as source:
        source.seek(max(0, log.stat().st_size - 65536))
        raw = source.read()
    try:
        return raw.decode("utf-8")
    except UnicodeDecodeError:
        return raw.decode(locale.getpreferredencoding(False), "replace")


def snapshot(root, config, places):
    """Kodun içerik özeti. Satır sonu farkı ve commit etmek özeti değiştirmez."""
    limited = {PurePosixPath(path).as_posix() for path in config["fileLimits"]}
    files = {}
    for name in {*listed(git(root, "ls-files", "-co", "--exclude-standard", "-z")), *limited}:
        path = root / name
        if path.is_symlink():
            body = b"link:" + os.fsencode(os.readlink(path))
        elif path.is_file():
            body = path.read_bytes().replace(b"\r\n", b"\n")
        else:
            continue
        ignored = any(fnmatchcase(name, pattern) for pattern in config["evidenceIgnore"])
        if ignored and name not in limited and not SECRET.search(to_text(body)):
            # İş dosyasına not yazmak yeşili bozmasın; açıklamayı silmek veya değiştirmek bozsun.
            explains = any(fnmatchcase(name, place) for place in places)
            reasons = [reason_in(line) for line in lines_of(to_text(body))] if explains else []
            if not any(reasons):
                continue
            body = json.dumps([reason for reason in reasons if reason]).encode()
        files[name] = hashlib.sha256(body).hexdigest()
    return files


def digest(files):
    return hashlib.sha256(json.dumps(sorted(files.items())).encode()).hexdigest()


def state_folder(root):
    folder = root / os.fsdecode(git(root, "rev-parse", "--git-path", "kontrol")).strip()
    folder.mkdir(parents=True, exist_ok=True)
    return folder


def is_fresh(root, config):
    record_path = state_folder(root) / "son.json"
    try:
        record = json.loads(record_path.read_text(encoding="utf-8"))
    except (OSError, ValueError):
        return False, "Bu kodda tamamlanmış bir kontrol kaydı yok."
    if record.get("result") != "green":
        return False, "Son kontrol kırmızıydı."
    if record.get("requestedBase"):
        return False, "Son kontrol elle seçilmiş bir tabanla koştu; --temel vermeden yeniden çalıştır."
    if record.get("digest") != digest(snapshot(root, config, record.get("reasonPlaces", []))):
        return False, "Kod, son yeşil kontrolden sonra değişti."
    return True, f"Son yeşil kontrol bu kod için geçerli ({record['time']})."


# --- Çıktı -----------------------------------------------------------------------------------------------------------


def say(text=""):
    print(text if len(text) <= LINE_WIDTH else text[: LINE_WIDTH - 1] + "…")


def show_findings(findings, limit):
    waiting = [finding for finding in findings if not finding.reason]
    explained = [finding for finding in findings if finding.reason]
    for finding in waiting[:limit]:
        say(f"BULGU {finding.id} {finding.path} | {finding.kind}: {finding.message}")
    for finding in explained[: max(0, limit - len(waiting))]:
        say(f"AÇIKLANDI {finding.id} {finding.path} | {finding.kind}: {finding.reason}")
    hidden = len(findings) - min(limit, len(findings))
    if hidden:
        say(f"... {hidden} bulgu daha var; hepsi için --fark kullan.")
    return waiting


def show_commands(results):
    room = TAIL_LINES
    for result in results:
        took = f"{result['seconds']:.1f} sn".replace(".", ",")
        if not result["problem"]:
            say(f"GEÇTİ {result['name']} ({took}) {result['summary']}".rstrip())
            continue
        say(f"KALDI {result['name']} ({took}): {result['problem']}. Tam çıktı: {result['log']}")
        for line in [row for row in result["tail"].splitlines() if row.strip()][-room:] if room else []:
            say("    " + line.rstrip())
        room = 0  # İlk hatanın sonu yeter; ötekiler günlük dosyasında.


def run_all(root, config, wanted_base):
    if not config["commands"]:
        raise Unchecked("kontrol.json içinde komut yok. Projenin gerçek test komutunu commands alanına yaz; "
                        "bilmiyorsan kullanıcıya sor.")
    folder = state_folder(root)
    record_path = folder / "son.json"
    record_path.unlink(missing_ok=True)  # Yarıda kesilen koşu eski yeşili geçerli göstermesin.
    base, label = resolve_base(root, wanted_base, config["baseBranch"])
    places = reason_places(root, base)
    findings, notes = scan(root, config, base, places)
    before = snapshot(root, config, places)
    results = [run_command(root, command, folder / f"{number}-{re.sub(r'[^A-Za-z0-9.-]+', '-', command['name'])}.log")
               for number, command in enumerate(config["commands"], 1)]
    after = snapshot(root, config, places)
    problems = list(over_limits(root, config["fileLimits"]))
    touched = sorted({name for name, _ in before.items() ^ after.items()})
    if touched:
        problems.append(f"Kontrol sürerken dosya değişti: {some(touched)}. "
                        "Üretilen dosyaysa .gitignore'a ekle, değilse yeniden çalıştır.")

    show_commands(results)
    waiting = show_findings(findings, SHOWN_FINDINGS)
    for problem in problems[:4]:
        say("SORUN " + problem)
    for note in notes:
        say("NOT " + note)
    explainable = [finding for finding in waiting if finding.can_be_explained]
    if explainable and places:
        say(f'Bulguyu düzelt. Bilerek yapıldıysa {" veya ".join(places)} dosyasına '
            f'"{explainable[0].id}: neden gerekli" biçiminde, nedeni en az {MIN_REASON} karakter olan bir satır ekle.')
    if len(explainable) < len(waiting):
        say("Gizli bilgi açıklamayla kapanmaz: değeri dosyadan çıkar; gerçekse anahtarı iptal edip yenile.")
    failed = [result for result in results if result["problem"]]
    green = not (failed or waiting or problems)
    record = {
        "time": datetime.now(timezone.utc).isoformat(timespec="seconds"),
        "result": "green" if green else "red",
        "commit": (git(root, "rev-parse", "-q", "--verify", "HEAD", optional=True) or b"").decode().strip(),
        "base": base,
        "requestedBase": wanted_base,
        "reasonPlaces": places,
        "digest": digest(after),
        "commands": [{key: value for key, value in result.items() if key != "tail"} for result in results],
        "findings": [{"id": f.id, "kind": f.kind, "path": f.path, "reason": f.reason} for f in findings],
        "problems": problems,
    }
    partial = record_path.with_suffix(".tmp")
    partial.write_text(json.dumps(record, indent=2), encoding="utf-8")
    os.replace(partial, record_path)
    explained = f" ({len(findings) - len(waiting)} açıklanmış)" if len(findings) > len(waiting) else ""
    say(f"SONUÇ: {'YEŞİL' if green else 'KIRMIZI'} | {len(results) - len(failed)}/{len(results)} komut geçti, "
        f"{len(waiting)} açık bulgu{explained}, {len(problems)} sorun | fark tabanı {label} ({base[:9]})")
    return 0 if green else 1


def scan_only(root, config, wanted_base):
    base, label = resolve_base(root, wanted_base, config["baseBranch"])
    findings, notes = scan(root, config, base, reason_places(root, base))
    waiting = show_findings(findings, len(findings))
    for note in notes:
        say("NOT " + note)
    say(f"FARK: {len(waiting)} açık, {len(findings) - len(waiting)} açıklanmış bulgu | "
        f"taban {label} ({base[:9]}) | testler koşmadı")
    return 1 if waiting else 0


def main(argv=None):
    if sys.version_info < (3, 11):
        print("YAPILAMADI: Python 3.11 veya yenisi gerekiyor.")
        return 2
    for stream in (sys.stdout, sys.stderr):
        if hasattr(stream, "reconfigure"):
            stream.reconfigure(encoding="utf-8", errors="replace")
    parser = argparse.ArgumentParser(description="Testleri çalıştırır, farkı tarar, tek sonuç verir.")
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--fark", action="store_true", help="yalnız farkı tara, bütün bulguları göster")
    mode.add_argument("--taze-mi", action="store_true", help="son yeşil sonuç şimdiki kod için geçerli mi")
    parser.add_argument("--temel", metavar="REF", default="", help="farkın karşılaştırılacağı dal veya commit")
    parser.add_argument("--kok", metavar="KLASÖR", default="", help="kontrol.json dosyasının bulunduğu klasör")
    args = parser.parse_args(argv)
    try:
        root = find_root(args.kok)
        config = load_config(root)
        git(root, "rev-parse", "--git-dir")
        if args.taze_mi:
            fresh, message = is_fresh(root, config)
            say(message)
            return 0 if fresh else 1
        return (scan_only if args.fark else run_all)(root, config, args.temel)
    except Unchecked as problem:
        print(f"YAPILAMADI: {problem}")
        return 2
    except KeyboardInterrupt:
        print("YAPILAMADI: kontrol yarıda kesildi.")
        return 2
    except Exception:  # Betiğin kendi hatası kırmızı sanılmasın.
        traceback.print_exc()
        print("YAPILAMADI: kontrol betiği beklenmeyen bir hatayla durdu.")
        return 2


if __name__ == "__main__":
    sys.exit(main())
