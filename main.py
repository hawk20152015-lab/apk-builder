# -*- coding: utf-8 -*-
"""
أرشيف الكتب — تطبيق موبايل لخزن صور الكتب الرسمية بعناوينها مباشرة
Python + Kivy 2.3.0 + KivyMD 1.2.0 + SQLite
"""
import os
import sqlite3
import textwrap
import threading
import uuid
from datetime import datetime

from kivy.utils import platform
from kivy.core.window import Window
from kivy.core.text import LabelBase
from kivy.clock import Clock
from kivy.lang import Builder
from kivy.metrics import dp, sp
from kivy.properties import (StringProperty, NumericProperty, BooleanProperty,
                             ListProperty, ObjectProperty)
from kivy.graphics.texture import Texture
from kivy.utils import get_color_from_hex as hx
from kivy.graphics.transformation import Matrix
from kivy.uix.screenmanager import ScreenManager, Screen, SlideTransition
from kivy.uix.textinput import TextInput
from kivy.uix.label import Label
from kivy.uix.image import Image
from kivy.uix.scatter import Scatter
from kivy.uix.boxlayout import BoxLayout
from kivy.uix.relativelayout import RelativeLayout
from kivy.uix.behaviors import ButtonBehavior

from kivymd.app import MDApp
from kivymd.uix.card import MDCard
from kivymd.uix.boxlayout import MDBoxLayout
from kivymd.uix.button import MDIconButton, MDFlatButton, MDRaisedButton
from kivymd.uix.dialog import MDDialog
from kivymd.toast import toast

import arabic_reshaper
try:
    from bidi.algorithm import get_display
except Exception:          # على الحاسبة بدون python-bidi: reshape فقط
    get_display = None

if platform == 'android':
    from androidstorage4kivy import SharedStorage, Chooser

# ---------------------------------------------------------------- الخط العربي
HERE = os.path.dirname(os.path.abspath(__file__))
FONT_R = os.path.join(HERE, 'ArFont-Regular.ttf')
FONT_B = os.path.join(HERE, 'ArFont-Bold.ttf')
if os.path.exists(FONT_R):
    # استبدال خطوط KivyMD و Kivy الافتراضية بالخط العربي
    for _n in ('Roboto', 'RobotoThin', 'RobotoLight', 'RobotoMedium', 'RobotoBlack'):
        _reg = FONT_B if _n in ('RobotoMedium', 'RobotoBlack') else FONT_R
        LabelBase.register(name=_n, fn_regular=_reg, fn_bold=FONT_B)


def ar(text):
    """تجهيز النص العربي للعرض (سطر واحد)."""
    if not text:
        return ''
    t = arabic_reshaper.reshape(str(text))
    if get_display:
        t = get_display(t)
    return t


def ar_lines(text, width=34):
    """نص عربي متعدد الأسطر: تقسيم يدوي ثم معالجة كل سطر وحده حتى لا ينعكس ترتيب الأسطر."""
    import textwrap
    out = []
    for para in str(text or '').split('\n'):
        out.extend(textwrap.wrap(para, width) or [''])
    return '\n'.join(ar(l) for l in out)


def card_title(text, two_lines):
    """عنوان البطاقة: سطران للعناوين الطويلة إذا كان هناك متسع."""
    if not two_lines or len(text) <= 20:
        return ar(text)
    lines = textwrap.wrap(text, 22) or ['']
    if len(lines) > 2:
        lines = [lines[0], lines[1][:20].rstrip() + '...']
    return '\n'.join(ar(t) for t in lines)


def show_toast(msg):
    # التوست على أندرويد أصلي ويعرض العربي بدون معالجة
    toast(msg if platform == 'android' else ar(msg))


# ---------------------------------------------------------------- الألوان
ACCENTS = ['#4F46E5', '#0EA5E9', '#10B981', '#F59E0B', '#F43F5E', '#8B5CF6', '#14B8A6', '#F97316']


def gradient(c_left, c_right, n=64):
    """نسيج متدرج أفقي يُستخدم للأزرار."""
    a, b = hx(c_left), hx(c_right)
    buf = bytearray()
    for i in range(n):
        t = i / (n - 1.0)
        buf += bytes(int(255 * (a[k] + (b[k] - a[k]) * t)) for k in range(4))
    tex = Texture.create(size=(n, 1), colorfmt='rgba')
    tex.blit_buffer(bytes(buf), colorfmt='rgba', bufferfmt='ubyte')
    tex.wrap = 'clamp_to_edge'
    return tex


def gradient3(c1, c2, c3, n=48):
    """نسيج متدرج قطري بثلاثة ألوان للرأس والشريط العلوي."""
    cols = [hx(c1), hx(c2), hx(c3)]
    buf = bytearray()
    for y in range(n):
        for x in range(n):
            t = (x + (n - 1 - y)) / (2.0 * (n - 1))
            a, b, u = (cols[0], cols[1], t * 2) if t < .5 else (cols[1], cols[2], t * 2 - 1)
            buf += bytes(int(255 * (a[k] + (b[k] - a[k]) * u)) for k in range(4))
    tex = Texture.create(size=(n, n), colorfmt='rgba')
    tex.blit_buffer(bytes(buf), colorfmt='rgba', bufferfmt='ubyte')
    tex.wrap = 'clamp_to_edge'
    return tex


def safe_name(text, default='كتاب'):
    s = ''.join(c for c in str(text or '') if c not in '\\/:*?"<>|\n\r\t').strip()
    return (s or default)[:60]


# ---------------------------------------------------------------- قاعدة البيانات
class DB:
    def __init__(self, path):
        self.con = sqlite3.connect(path)
        self.con.row_factory = sqlite3.Row
        self.con.execute('PRAGMA foreign_keys = ON')
        self.con.executescript('''
        CREATE TABLE IF NOT EXISTS depts(
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            name TEXT NOT NULL,
            created TEXT);
        CREATE TABLE IF NOT EXISTS letters(
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            dept_id INTEGER NOT NULL REFERENCES depts(id) ON DELETE CASCADE,
            title TEXT NOT NULL,
            owner TEXT,
            created TEXT);
        CREATE TABLE IF NOT EXISTS images(
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            letter_id INTEGER NOT NULL REFERENCES letters(id) ON DELETE CASCADE,
            file TEXT NOT NULL,
            thumb TEXT,
            pos INTEGER DEFAULT 0);
        CREATE INDEX IF NOT EXISTS ix_letters_dept ON letters(dept_id);
        CREATE INDEX IF NOT EXISTS ix_images_letter ON images(letter_id);
        ''')
        cols = [r[1] for r in self.con.execute('PRAGMA table_info(images)')]
        if 'kind' not in cols:      # ترقية قاعدة بيانات الإصدارات السابقة
            self.con.execute("ALTER TABLE images ADD COLUMN kind TEXT DEFAULT 'img'")
        if 'orig' not in cols:
            self.con.execute('ALTER TABLE images ADD COLUMN orig TEXT')
        self.con.commit()

    @staticmethod
    def now():
        return datetime.now().strftime('%Y-%m-%d %H:%M')

    def stats(self):
        q = lambda t: self.con.execute('SELECT COUNT(*) FROM ' + t).fetchone()[0]
        return q("depts WHERE name != ''"), q('letters'), q('images')

    def dept_name(self, dept_id):
        r = self.con.execute('SELECT name FROM depts WHERE id = ?', (dept_id,)).fetchone()
        return r['name'] if r else ''

    # ---- الدوائر
    def depts(self, q=''):
        return self.con.execute('''
            SELECT d.*, (SELECT COUNT(*) FROM letters l WHERE l.dept_id = d.id) AS n
            FROM depts d WHERE d.name != '' AND d.name LIKE ? ORDER BY d.name''', ('%' + q + '%',)).fetchall()

    def dept_exists(self, name, exclude_id=0):
        return self.con.execute('SELECT 1 FROM depts WHERE name = ? AND id != ?',
                                (name, exclude_id)).fetchone() is not None

    def add_dept(self, name):
        self.con.execute('INSERT INTO depts(name, created) VALUES(?, ?)', (name, self.now()))
        self.con.commit()

    def direct_dept(self):
        """دائرة مخفية (بلا اسم) تُحفظ فيها الكتب المضافة مباشرة، حتى تبقى
        النسخ الاحتياطية متوافقة مع الإصدارات السابقة."""
        row = self.con.execute("SELECT id FROM depts WHERE name = ''").fetchone()
        if row:
            return row['id']
        cur = self.con.execute("INSERT INTO depts(name, created) VALUES('', ?)", (self.now(),))
        self.con.commit()
        return cur.lastrowid

    def rename_dept(self, dept_id, name):
        self.con.execute('UPDATE depts SET name = ? WHERE id = ?', (name, dept_id))
        self.con.commit()

    def delete_dept(self, dept_id):
        files = self.con.execute('''
            SELECT i.file, i.thumb FROM images i JOIN letters l ON l.id = i.letter_id
            WHERE l.dept_id = ?''', (dept_id,)).fetchall()
        self.con.execute('DELETE FROM depts WHERE id = ?', (dept_id,))
        self.con.commit()
        return [f for r in files for f in (r['file'], r['thumb'])]

    # ---- الكتب
    def letters(self, dept_id, q=''):
        like = '%' + q + '%'
        return self.con.execute('''
            SELECT l.*,
              (SELECT COUNT(*) FROM images i WHERE i.letter_id = l.id) AS n,
              (SELECT thumb FROM images i WHERE i.letter_id = l.id AND IFNULL(i.kind, 'img') = 'img'
               ORDER BY pos, id LIMIT 1) AS th
            FROM letters l
            WHERE l.dept_id = ? AND (l.title LIKE ? OR IFNULL(l.owner, '') LIKE ?)
            ORDER BY l.id DESC''', (dept_id, like, like)).fetchall()

    def all_letters(self, q='', limit=30, offset=0):
        like = '%' + q + '%'
        return self.con.execute('''
            SELECT l.*, d.name AS dept,
              (SELECT COUNT(*) FROM images i WHERE i.letter_id = l.id) AS n,
              (SELECT thumb FROM images i WHERE i.letter_id = l.id AND IFNULL(i.kind, 'img') = 'img'
               ORDER BY pos, id LIMIT 1) AS th
            FROM letters l JOIN depts d ON d.id = l.dept_id
            WHERE l.title LIKE ? OR IFNULL(l.owner, '') LIKE ? OR d.name LIKE ?
            ORDER BY l.id DESC LIMIT ? OFFSET ?''', (like, like, like, limit, offset)).fetchall()

    def get_letter(self, letter_id):
        return self.con.execute('SELECT * FROM letters WHERE id = ?', (letter_id,)).fetchone()

    def add_letter(self, dept_id, title, owner):
        cur = self.con.execute(
            'INSERT INTO letters(dept_id, title, owner, created) VALUES(?, ?, ?, ?)',
            (dept_id, title, owner, self.now()))
        self.con.commit()
        return cur.lastrowid

    def update_letter(self, letter_id, title, owner):
        self.con.execute('UPDATE letters SET title = ?, owner = ? WHERE id = ?',
                         (title, owner, letter_id))
        self.con.commit()

    def delete_letter(self, letter_id):
        files = self.con.execute('SELECT file, thumb FROM images WHERE letter_id = ?',
                                 (letter_id,)).fetchall()
        self.con.execute('DELETE FROM letters WHERE id = ?', (letter_id,))
        self.con.commit()
        return [f for r in files for f in (r['file'], r['thumb'])]

    # ---- الصور
    def images(self, letter_id):
        return self.con.execute('SELECT * FROM images WHERE letter_id = ? ORDER BY pos, id',
                                (letter_id,)).fetchall()

    def add_image(self, letter_id, file, thumb, pos, kind='img', orig=None):
        cur = self.con.execute(
            'INSERT INTO images(letter_id, file, thumb, pos, kind, orig) VALUES(?, ?, ?, ?, ?, ?)',
            (letter_id, file, thumb, pos, kind, orig))
        return cur.lastrowid

    def set_image_pos(self, image_id, pos):
        self.con.execute('UPDATE images SET pos = ? WHERE id = ?', (pos, image_id))

    def delete_image(self, image_id):
        self.con.execute('DELETE FROM images WHERE id = ?', (image_id,))

    def commit(self):
        self.con.commit()


# ---------------------------------------------------------------- معالجة الصور والملفات
IMG_EXTS = ('.jpg', '.jpeg', '.png', '.webp', '.bmp')
DOC_EXTS = {'.pdf': 'pdf', '.doc': 'word', '.docx': 'word'}
MIMES = {'.pdf': 'application/pdf',
         '.doc': 'application/msword',
         '.docx': 'application/vnd.openxmlformats-officedocument.wordprocessingml.document'}


def import_any(src, store_dir, mode):
    """mode = 'img' للصور، 'doc' لملفات وورد و PDF. يرجع dict أو يرفع خطأ."""
    base = os.path.basename(src)
    ext = os.path.splitext(base)[1].lower()
    if mode == 'doc':
        if ext not in DOC_EXTS:
            raise ValueError('unsupported: ' + base)
        import shutil
        name = uuid.uuid4().hex + ext
        shutil.copyfile(src, os.path.join(store_dir, name))
        return {'id': None, 'file': name, 'thumb': None, 'kind': DOC_EXTS[ext], 'orig': base}
    big, th = import_image(src, store_dir)
    return {'id': None, 'file': big, 'thumb': th, 'kind': 'img', 'orig': base}


def import_image(src, img_dir):
    """نسخ الصورة لمجلد التطبيق: تصحيح الاتجاه، تصغير معقول، ومصغّرة للقوائم."""
    name = uuid.uuid4().hex
    big, th = name + '.jpg', name + '_t.jpg'
    try:
        from PIL import Image as PImage, ImageOps
    except ImportError:
        import shutil
        ext = os.path.splitext(src)[1] or '.jpg'
        shutil.copy(src, os.path.join(img_dir, name + ext))
        return name + ext, name + ext
    im = PImage.open(src)
    im = ImageOps.exif_transpose(im)
    if im.mode != 'RGB':
        im = im.convert('RGB')
    if max(im.size) > 3000:                    # يبقى واضحاً للقراءة ويوفر المساحة
        im.thumbnail((3000, 3000))
    im.save(os.path.join(img_dir, big), 'JPEG', quality=90)
    im.thumbnail((360, 360))
    im.save(os.path.join(img_dir, th), 'JPEG', quality=80)
    return big, th


# ---------------------------------------------------------------- عناصر الواجهة
class ArabicInput(TextInput):
    """حقل إدخال عربي: النص الحقيقي في raw، والمعروض مُعالج."""
    raw = StringProperty('')
    hint_raw = StringProperty('')

    def __init__(self, **kw):
        super().__init__(**kw)
        self.multiline = False
        self.write_tab = False
        self.halign = 'right'
        self.keyboard_suggestions = False
        self.font_size = sp(17)
        self.bind(hint_raw=self._hint)
        self._hint()

    def _hint(self, *a):
        self.hint_text = ar(self.hint_raw)

    def insert_text(self, substring, from_undo=False):
        substring = substring.replace('\n', '').replace('\r', '')
        if substring:
            self.raw += substring
            self._show()

    def do_backspace(self, from_undo=False, mode='bkspc'):
        if self.raw:
            self.raw = self.raw[:-1]
            self._show()

    def set_raw(self, text):
        self.raw = text or ''
        self._show()

    def _show(self):
        self.text = ar(self.raw)
        Clock.schedule_once(lambda dt: setattr(self, 'cursor', (0, 0)), 0)


class ActionBtn(MDCard):
    text = StringProperty('')
    bg = ListProperty([0.49, 0.23, 0.93, 1])
    use_grad = BooleanProperty(False)


class DeptCard(MDCard):
    dept_id = NumericProperty(0)
    name_raw = StringProperty('')
    count = NumericProperty(0)
    accent = ListProperty([0.49, 0.23, 0.93, 1])


class LetterCard(MDCard):
    letter_id = NumericProperty(0)
    title_raw = StringProperty('')
    owner_raw = StringProperty('')
    dept_raw = StringProperty('')
    date = StringProperty('')
    n = NumericProperty(0)
    thumb = StringProperty('')
    accent = ListProperty([0.49, 0.23, 0.93, 1])


class IconBadge(RelativeLayout):
    accent = ListProperty([0.49, 0.23, 0.93, 1])
    icon = StringProperty('folder')


class Pill(Label):
    accent = ListProperty([0.49, 0.23, 0.93, 1])
    raw = StringProperty('')


class StatChip(BoxLayout):
    value = StringProperty('0')
    label = StringProperty('')
    icon = StringProperty('folder')


class ThumbButton(ButtonBehavior, Image):
    pass


class DocTile(ButtonBehavior, RelativeLayout):
    kind = StringProperty('pdf')
    fname = StringProperty('')


class ZoomScatter(Scatter):
    """تكبير بإصبعين، نقرتان للتكبير/الإرجاع، سحب جانبي للتنقل."""
    viewer = ObjectProperty(None, allownone=True)

    def __init__(self, **kw):
        self._busy = False
        super().__init__(**kw)
        self.do_rotation = False
        self.scale_min = 1
        self.scale_max = 6
        self.auto_bring_to_front = False
        self.do_translation = False
        self.bind(scale=self._on_scale)

    def _on_scale(self, *a):
        if self._busy:
            return
        self._busy = True
        try:
            zoomed = self.scale > 1.02
            self.do_translation = zoomed
            if not zoomed and self.parent is not None \
                    and tuple(self.pos) != tuple(self.parent.pos):
                self.pos = self.parent.pos
        finally:
            self._busy = False

    def reset(self):
        self._busy = True
        try:
            self.transform = Matrix()
            if self.parent is not None:
                self.pos = self.parent.pos
            self.do_translation = False
        finally:
            self._busy = False

    def on_touch_down(self, touch):
        if self.parent is None or not self.parent.collide_point(*touch.pos):
            return False
        if touch.is_double_tap:
            if self.scale > 1.02:
                self.reset()
            else:
                self.apply_transform(Matrix().scale(2.5, 2.5, 2.5), anchor=touch.pos)
            return True
        return super().on_touch_down(touch)

    def on_touch_up(self, touch):
        if touch.grab_current is self and self.scale <= 1.02 and self.viewer:
            dx, dy = touch.x - touch.ox, touch.y - touch.oy
            if abs(dx) > dp(60) and abs(dx) > abs(dy) * 1.5:
                self.viewer.step(1 if dx > 0 else -1)
        return super().on_touch_up(touch)


# ---------------------------------------------------------------- الشاشات
class LetterActions:
    """حذف ومشاركة الكتاب من بطاقته (الرئيسية وشاشة الدائرة)."""
    def delete_letter(self, letter_id, title):
        app = MDApp.get_running_app()

        def ok():
            app.remove_files(app.db.delete_letter(letter_id))
            self.refresh()
            show_toast('تم حذف الكتاب')
        app.confirm('حذف الكتاب وصوره؟', title, ok)

    def share_letter(self, letter_id):
        app = MDApp.get_running_app()
        r = app.db.get_letter(letter_id)
        if not r:
            return
        items = [{'file': i['file'], 'kind': i['kind'] or 'img', 'orig': i['orig'] or ''}
                 for i in app.db.images(letter_id)]
        app.share_letter(items, r['title'], r['owner'] or '', app.db.dept_name(r['dept_id']))


class HomeScreen(LetterActions, Screen):
    """الشاشة الرئيسية: كل الكتب مباشرة، والأحدث أولاً."""
    PAGE = 30

    def on_kv_post(self, base):
        self.shown, self.more = 0, False

    def on_pre_enter(self, *a):
        self.refresh(keep=True)

    def refresh(self, *a, keep=False):
        app = MDApp.get_running_app()
        want = max(self.PAGE, self.shown) if keep else self.PAGE
        self.ids.box.clear_widgets()
        self.shown = 0
        self._append(want)
        if not keep:
            self.ids.scroll.scroll_y = 1
        nd, nl, ni = app.db.stats()
        self.ids.st_l.value, self.ids.st_i.value = str(nl), str(ni)
        has = nd > 0
        b = self.ids.depts_btn
        b.opacity, b.disabled = (1, False) if has else (0, True)
        self.ids.empty.text = '' if self.shown else ar(
            'لا توجد نتائج' if self.ids.search.raw.strip() else 'لا توجد كتب بعد — اضغط + للإضافة')

    def _append(self, count):
        app = MDApp.get_running_app()
        rows = app.db.all_letters(self.ids.search.raw.strip(), count, self.shown)
        for r in rows:
            self.ids.box.add_widget(LetterCard(
                letter_id=r['id'], title_raw=r['title'], owner_raw=r['owner'] or '',
                dept_raw=r['dept'], date=(r['created'] or '')[:10], n=r['n'],
                thumb=app.path(r['th']) if r['th'] else '',
                accent=app.accent_for(r['dept_id'] if r['dept'] else r['id'])))
        self.shown += len(rows)
        self.more = len(rows) == count

    def on_scroll(self, sv):
        # تحميل بقية الكتب عند الاقتراب من نهاية القائمة
        if self.more and sv.scroll_y < .1:
            self.more = False
            Clock.schedule_once(self._load_more, 0)

    def _load_more(self, dt):
        sv, box = self.ids.scroll, self.ids.box
        top = (1 - sv.scroll_y) * max(0, box.height - sv.height)
        self._append(self.PAGE)

        def fix(dt):
            span = box.height - sv.height
            if span > 0:
                sv.scroll_y = max(0, min(1, 1 - top / span))
        Clock.schedule_once(fix, 0)


class DeptScreen(Screen):
    def on_pre_enter(self, *a):
        self.refresh()

    def refresh(self, *a):
        app = MDApp.get_running_app()
        q = self.ids.search.raw.strip()
        box = self.ids.box
        box.clear_widgets()
        rows = app.db.depts(q)
        for r in rows:
            box.add_widget(DeptCard(dept_id=r['id'], name_raw=r['name'], count=r['n'],
                                   accent=app.accent_for(r['id'])))
        self.ids.empty.text = '' if rows else ar(
            'لا توجد نتائج' if q else 'لا توجد دوائر بعد — اضغط + للإضافة')

    def add_dept(self):
        app = MDApp.get_running_app()

        def ok(name):
            if app.db.dept_exists(name):
                show_toast('هذه الدائرة موجودة مسبقاً')
                return
            app.db.add_dept(name)
            self.refresh()
        app.ask_text('دائرة جديدة', '', 'اسم الدائرة', ok)

    def rename_dept(self, dept_id, name):
        app = MDApp.get_running_app()

        def ok(new):
            if app.db.dept_exists(new, dept_id):
                show_toast('هذه الدائرة موجودة مسبقاً')
                return
            app.db.rename_dept(dept_id, new)
            self.refresh()
        app.ask_text('تعديل اسم الدائرة', name, 'اسم الدائرة', ok)

    def delete_dept(self, dept_id, name):
        app = MDApp.get_running_app()

        def ok():
            app.remove_files(app.db.delete_dept(dept_id))
            self.refresh()
            show_toast('تم حذف الدائرة')
        app.confirm('حذف الدائرة وكل كتبها؟', name, ok)


class LettersScreen(LetterActions, Screen):
    dept_id = NumericProperty(0)
    dept_name = StringProperty('')

    def on_pre_enter(self, *a):
        self.refresh()

    def refresh(self, *a):
        app = MDApp.get_running_app()
        q = self.ids.search.raw.strip()
        box = self.ids.box
        box.clear_widgets()
        rows = app.db.letters(self.dept_id, q)
        for r in rows:
            box.add_widget(LetterCard(
                letter_id=r['id'], title_raw=r['title'], owner_raw=r['owner'] or '',
                date=(r['created'] or '')[:10], n=r['n'],
                thumb=app.path(r['th']) if r['th'] else '', accent=app.accent_for(self.dept_id)))
        self.ids.empty.text = '' if rows else ar(
            'لا توجد نتائج' if q else 'لا توجد كتب — اضغط + لإضافة كتاب')


class LetterScreen(Screen):
    show_owner = BooleanProperty(False)

    def on_kv_post(self, base):
        self.items, self.removed = [], []
        self.dirty = self.busy = False
        self.dept_id, self.letter_id = 0, None
        self.ids.title.bind(raw=self._mark)
        self.ids.owner.bind(raw=self._mark)

    def _mark(self, *a):
        self.dirty = True

    def load(self, dept_id, letter_id=None):
        app = MDApp.get_running_app()
        # dept_id = None: كتاب مضاف مباشرة بدون دائرة
        self.dept_id, self.letter_id = dept_id, letter_id
        self.items, self.removed = [], []
        self.set_busy(False)
        if letter_id:
            r = app.db.get_letter(letter_id)
            self.ids.title.set_raw(r['title'])
            self.ids.owner.set_raw(r['owner'] or '')
            self.ids.date_lbl.text = ar('تاريخ الإضافة: ' + (r['created'] or ''))
            self.items = [{'id': i['id'], 'file': i['file'], 'thumb': i['thumb'],
                           'kind': i['kind'] or 'img', 'orig': i['orig'] or ''}
                          for i in app.db.images(letter_id)]
            self.ids.hdr.text = ar('تفاصيل الكتاب')
        else:
            self.ids.title.set_raw('')
            self.ids.owner.set_raw('')
            self.ids.date_lbl.text = ''
            self.ids.hdr.text = ar('كتاب جديد')
        # الإضافة بالعنوان فقط؛ حقل صاحب الشأن يظهر للكتب القديمة التي تحتويه
        self.show_owner = bool(self.ids.owner.raw)
        self.dirty = False
        self.render_images()

    def render_images(self):
        app = MDApp.get_running_app()
        grid = self.ids.grid
        grid.clear_widgets()
        for idx, it in enumerate(self.items):
            cell = RelativeLayout(size_hint_y=None, height=dp(130))
            if it['kind'] == 'img':
                cell.add_widget(ThumbButton(source=app.path(it['thumb']), fit_mode='cover',
                                            on_release=lambda w, i=idx: self.open_viewer(i)))
            else:
                cell.add_widget(DocTile(kind=it['kind'], fname=it['orig'] or it['file'],
                                        on_release=lambda w, i=idx: self.open_doc(i)))
            cell.add_widget(MDIconButton(icon='close-circle', theme_icon_color='Custom',
                                         icon_color=(.85, .15, .15, 1) if it['kind'] == 'img'
                                         else (1, 1, 1, 1),
                                         pos_hint={'x': 0, 'top': 1},
                                         on_release=lambda w, i=idx: self.remove_image(i)))
            grid.add_widget(cell)
        n = len(self.items)
        ni = sum(1 for it in self.items if it['kind'] == 'img')
        self.ids.img_count.text = ar('المرفقات: %d صورة  •  %d ملف' % (ni, n - ni))
        self.ids.no_imgs.text = '' if n else ar('لا توجد مرفقات بعد')

    def set_busy(self, busy):
        self.busy = busy
        self.ids.busy.text = ar('جاري إضافة المرفقات...') if busy else ''
        self.ids.busy.height = dp(30) if busy else 0

    def add_images(self):
        if not self.busy:
            MDApp.get_running_app().pick_files(self, 'img')

    def add_docs(self):
        if not self.busy:
            MDApp.get_running_app().pick_files(self, 'doc')

    def add_imported(self, done, total, mode='img'):
        self.items.extend(done)
        if done:
            self.dirty = True
        self.set_busy(False)
        self.render_images()
        if len(done) < total:
            show_toast('تعذرت إضافة بعض الصور' if mode == 'img'
                       else 'يُقبل فقط ملفات PDF و Word')

    def open_doc(self, idx):
        it = self.items[idx]
        MDApp.get_running_app().doc_actions(it['file'], it['orig'] or it['file'])

    def remove_image(self, idx):
        app = MDApp.get_running_app()
        it = self.items.pop(idx)
        if it['id'] is None:
            app.remove_files([it['file'], it['thumb']])
        else:
            self.removed.append(it)
        self.dirty = True
        self.render_images()

    def open_viewer(self, idx):
        app = MDApp.get_running_app()
        imgs = [i for i, it in enumerate(self.items) if it['kind'] == 'img']
        app.open_viewer([app.path(self.items[i]['file']) for i in imgs], imgs.index(idx))

    def share(self):
        if self.busy:
            return
        app = MDApp.get_running_app()
        title = self.ids.title.raw.strip()
        app.share_letter(self.items, title, self.ids.owner.raw.strip(),
                         app.db.dept_name(self.dept_id))

    def save(self):
        if self.busy:
            return
        app = MDApp.get_running_app()
        db = app.db
        title = self.ids.title.raw.strip()
        owner = self.ids.owner.raw.strip()
        if not title:
            show_toast('اكتب عنوان الكتاب')
            return
        if self.letter_id is None:
            if self.dept_id is None:
                self.dept_id = db.direct_dept()
            self.letter_id = db.add_letter(self.dept_id, title, owner)
        else:
            db.update_letter(self.letter_id, title, owner)
        for it in self.removed:
            db.delete_image(it['id'])
        for pos, it in enumerate(self.items):
            if it['id'] is None:
                it['id'] = db.add_image(self.letter_id, it['file'], it['thumb'], pos,
                                        it['kind'], it['orig'])
            else:
                db.set_image_pos(it['id'], pos)
        db.commit()
        app.remove_files([f for it in self.removed for f in (it['file'], it['thumb'])])
        self.removed = []
        self.dirty = False
        show_toast('تم الحفظ')
        app.switch(app.letter_from, forward=False)

    def try_close(self):
        if self.busy:
            return
        if self.dirty:
            MDApp.get_running_app().confirm('الخروج بدون حفظ؟', 'ستفقد التغييرات الأخيرة',
                                            self._discard, ok_text='خروج')
        else:
            self._discard()

    def _discard(self):
        app = MDApp.get_running_app()
        app.remove_files([f for it in self.items if it['id'] is None
                          for f in (it['file'], it['thumb'])])
        self.items, self.removed, self.dirty = [], [], False
        app.switch(app.letter_from, forward=False)


class ViewerScreen(Screen):
    def on_kv_post(self, base):
        self.paths, self.idx = [], 0
        self.ids.sc.viewer = self

    def show(self, paths, idx):
        self.paths, self.idx = paths, idx
        self._load()

    def _load(self):
        if not self.paths:
            return
        self.ids.img.source = self.paths[self.idx]
        self.ids.sc.reset()
        self.ids.counter.text = '%d / %d' % (self.idx + 1, len(self.paths))

    def step(self, d):
        new = self.idx + d
        if 0 <= new < len(self.paths):
            self.idx = new
            self._load()

    def share_current(self):
        if not self.paths:
            return
        app = MDApp.get_running_app()
        title = app.root.get_screen('letter').ids.title.raw.strip()
        name = '%s - %d.jpg' % (safe_name(title), self.idx + 1)
        app.share_paths([(self.paths[self.idx], name)], ar_text=title)

    def on_leave(self, *a):
        self.ids.img.source = ''


# ---------------------------------------------------------------- KV
KV = r'''
#:import hx kivy.utils.get_color_from_hex

<RLabel@Label>:
    color: app.c_text
    font_size: sp(15)
    halign: 'right'
    valign: 'middle'
    size_hint_y: None
    height: dp(26)
    text_size: self.size
    shorten: True
    shorten_from: 'left'

<BarTitle@Label>:
    font_size: sp(19)
    bold: True
    color: 1, 1, 1, 1
    halign: 'right'
    valign: 'middle'
    text_size: self.size
    shorten: True
    shorten_from: 'left'

<TopBar@BoxLayout>:
    size_hint_y: None
    height: dp(64)
    padding: dp(6), 0, dp(10), 0
    spacing: dp(4)
    canvas.before:
        Color:
            rgba: 1, 1, 1, 1
        RoundedRectangle:
            pos: self.pos
            size: self.size
            radius: [0, 0, dp(22), dp(22)]
            texture: app.hero

<WhiteIcon@MDIconButton>:
    theme_icon_color: 'Custom'
    icon_color: 1, 1, 1, 1
    pos_hint: {'center_y': .5}

<EmptyLabel@Label>:
    color: app.c_muted
    font_size: sp(16)
    size_hint: None, None
    size: self.texture_size
    pos_hint: {'center_x': .5, 'center_y': .45}

<AppFab@MDFloatingActionButton>:
    icon: 'plus'
    icon_color: 1, 1, 1, 1
    theme_icon_color: 'Custom'
    md_bg_color: app.c_accent
    elevation: 3
    pos_hint: {}

<ArabicInput>:
    background_normal: ''
    background_active: ''
    background_color: 1, 1, 1, 1
    foreground_color: app.c_text
    hint_text_color: .58, .62, .72, 1
    cursor_color: app.c_primary
    padding: [dp(14), max(0, (self.height - self.line_height) / 2.0), dp(14), 0]
    canvas.after:
        Color:
            rgba: app.c_primary if self.focus else (.86, .89, .95, 1)
        Line:
            rounded_rectangle: self.x, self.y, self.width, self.height, dp(14)
            width: 1.7 if self.focus else 1.1

<ActionBtn>:
    size_hint_y: None
    height: dp(52)
    radius: [dp(16)]
    ripple_behavior: True
    md_bg_color: 0, 0, 0, 0
    canvas.before:
        Color:
            rgba: (1, 1, 1, 1) if root.use_grad else root.bg
        RoundedRectangle:
            pos: self.pos
            size: self.size
            radius: [dp(16)]
            texture: app.grad if root.use_grad else None
    Label:
        text: app.ar(root.text)
        bold: True
        font_size: sp(16)
        color: 1, 1, 1, 1

<IconBadge>:
    size_hint: None, None
    size: dp(52), dp(52)
    pos_hint: {'center_y': .5}
    canvas.before:
        Color:
            rgba: root.accent[0], root.accent[1], root.accent[2], .22
        RoundedRectangle:
            pos: dp(3), dp(-3)
            size: self.size
            radius: [dp(16)]
        Color:
            rgba: root.accent
        RoundedRectangle:
            pos: 0, 0
            size: self.size
            radius: [dp(16)]
        Color:
            rgba: 1, 1, 1, .18
        Ellipse:
            pos: self.width * .45, self.height * .45
            size: self.width * .7, self.height * .7
            angle_start: 180
            angle_end: 270
    MDIcon:
        icon: root.icon
        halign: 'center'
        theme_text_color: 'Custom'
        text_color: 1, 1, 1, 1
        font_size: sp(26)
        size_hint: None, None
        size: self.texture_size
        pos_hint: {'center_x': .5, 'center_y': .5}

<Pill>:
    text: app.ar(self.raw)
    font_size: sp(12.5)
    bold: True
    color: self.accent
    size_hint: None, None
    size: self.texture_size[0] + dp(20), dp(24)
    canvas.before:
        Color:
            rgba: self.accent[0], self.accent[1], self.accent[2], .12
        RoundedRectangle:
            pos: self.pos
            size: self.size
            radius: [dp(12)]

<StatChip>:
    orientation: 'vertical'
    padding: dp(6), dp(8)
    canvas.before:
        Color:
            rgba: 1, 1, 1, .16
        RoundedRectangle:
            pos: self.pos
            size: self.size
            radius: [dp(16)]
        Color:
            rgba: 1, 1, 1, .28
        Line:
            rounded_rectangle: self.x, self.y, self.width, self.height, dp(16)
            width: 1
    BoxLayout:
        spacing: dp(4)
        Widget
        Label:
            text: root.value
            bold: True
            font_size: sp(22)
            color: 1, 1, 1, 1
            size_hint_x: None
            width: self.texture_size[0]
        MDIcon:
            icon: root.icon
            theme_text_color: 'Custom'
            text_color: hx('#FDE68A')
            font_size: sp(18)
            size_hint_x: None
            width: dp(22)
            pos_hint: {'center_y': .5}
        Widget
    Label:
        text: app.ar(root.label)
        font_size: sp(12.5)
        color: 1, 1, 1, .88
        size_hint_y: None
        height: dp(18)

<DocTile>:
    canvas.before:
        Color:
            rgba: app.c_pdf if root.kind == 'pdf' else app.c_word
        RoundedRectangle:
            pos: 0, 0
            size: self.size
            radius: [dp(14)]
    MDIcon:
        icon: 'file-pdf-box' if root.kind == 'pdf' else 'file-word-box'
        theme_text_color: 'Custom'
        text_color: 1, 1, 1, 1
        font_size: sp(46)
        halign: 'center'
        size_hint: None, None
        size: self.texture_size
        pos_hint: {'center_x': .5, 'center_y': .62}
    Label:
        text: app.ar(root.fname)
        font_size: sp(12)
        color: 1, 1, 1, 1
        halign: 'center'
        valign: 'middle'
        size_hint: None, None
        size: root.width - dp(10), dp(34)
        pos: dp(5), dp(6)
        text_size: self.size
        shorten: True
        shorten_from: 'right'

<SmallIcon@MDIconButton>:
    theme_icon_color: 'Custom'
    icon_size: sp(21)
    pos_hint: {'center_y': .5}
    size_hint_x: None
    width: dp(38)

<DeptCard>:
    size_hint_y: None
    height: dp(86)
    radius: [dp(20)]
    elevation: 1
    shadow_softness: 6
    shadow_offset: 0, -2
    padding: dp(2), 0, dp(14), 0
    spacing: dp(10)
    md_bg_color: 1, 1, 1, 1
    ripple_behavior: True
    on_release: app.open_dept(root.dept_id, root.name_raw)
    SmallIcon:
        icon: 'trash-can-outline'
        icon_color: app.c_red
        on_release: app.root.get_screen('depts').delete_dept(root.dept_id, root.name_raw)
    SmallIcon:
        icon: 'pencil-outline'
        icon_color: app.c_muted
        on_release: app.root.get_screen('depts').rename_dept(root.dept_id, root.name_raw)
    BoxLayout:
        orientation: 'vertical'
        padding: 0, dp(14)
        spacing: dp(4)
        Label:
            text: app.ar(root.name_raw)
            font_size: sp(18)
            bold: True
            color: app.c_text
            halign: 'right'
            valign: 'middle'
            text_size: self.size
            shorten: True
            shorten_from: 'left'
        AnchorLayout:
            anchor_x: 'right'
            size_hint_y: None
            height: dp(24)
            Pill:
                accent: root.accent
                raw: str(root.count) + ' كتاب'
    IconBadge:
        accent: root.accent
        icon: 'folder-open'

<LetterCard>:
    size_hint_y: None
    height: dp(108)
    radius: [dp(20)]
    elevation: 1
    shadow_softness: 6
    shadow_offset: 0, -2
    padding: dp(2), dp(10), dp(12), dp(10)
    spacing: dp(10)
    md_bg_color: 1, 1, 1, 1
    ripple_behavior: True
    on_release: app.open_letter(root.letter_id)
    BoxLayout:
        orientation: 'vertical'
        size_hint_x: None
        width: dp(40)
        SmallIcon:
            icon: 'share-variant'
            icon_color: app.c_sky
            pos_hint: {'center_x': .5}
            on_release: app.root.current_screen.share_letter(root.letter_id)
        SmallIcon:
            icon: 'trash-can-outline'
            icon_color: app.c_red
            pos_hint: {'center_x': .5}
            on_release: app.root.current_screen.delete_letter(root.letter_id, root.title_raw)
    BoxLayout:
        orientation: 'vertical'
        spacing: dp(2)
        Label:
            text: app.card_title(root.title_raw, not (root.owner_raw or root.dept_raw))
            font_size: sp(15) if '\n' in self.text else sp(17)
            line_height: .85 if '\n' in self.text else 1
            bold: True
            color: app.c_text
            halign: 'right'
            valign: 'middle'
            text_size: self.width, (None if '\n' in self.text else self.height)
            shorten: '\n' not in self.text
            shorten_from: 'left'
        BoxLayout:
            spacing: dp(4)
            opacity: 1 if root.owner_raw or root.dept_raw else 0
            size_hint_y: 1 if root.owner_raw or root.dept_raw else None
            height: 0
            Label:
                text: app.ar('  •  '.join(t for t in (root.owner_raw, root.dept_raw) if t))
                font_size: sp(14)
                color: app.c_sub
                halign: 'right'
                valign: 'middle'
                text_size: self.size
                shorten: True
                shorten_from: 'left'
            MDIcon:
                icon: 'account-outline' if root.owner_raw else 'folder-outline'
                theme_text_color: 'Custom'
                text_color: app.c_muted
                font_size: sp(17)
                size_hint_x: None
                width: dp(20)
                pos_hint: {'center_y': .5}
        BoxLayout:
            size_hint_y: None
            height: dp(26)
            spacing: dp(6)
            Widget
            Pill:
                accent: app.c_muted
                raw: root.date
                pos_hint: {'center_y': .5}
            Pill:
                accent: root.accent
                raw: str(root.n) + ' مرفق'
                pos_hint: {'center_y': .5}
    RelativeLayout:
        size_hint_x: None
        width: dp(78)
        canvas.before:
            Color:
                rgba: root.accent[0], root.accent[1], root.accent[2], .12
            RoundedRectangle:
                pos: 0, 0
                size: self.size
                radius: [dp(14)]
        MDIcon:
            icon: 'file-document-outline'
            halign: 'center'
            theme_text_color: 'Custom'
            text_color: root.accent
            font_size: sp(32)
            opacity: 0 if root.thumb else 1
        Image:
            source: root.thumb
            fit_mode: 'cover'
            opacity: 1 if root.thumb else 0

<Footer@BoxLayout>:
    size_hint_y: None
    height: dp(42)
    spacing: dp(6)
    canvas.before:
        Color:
            rgba: 1, 1, 1, 1
        Rectangle:
            pos: self.pos
            size: self.size
        Color:
            rgba: 1, 1, 1, 1
        Rectangle:
            pos: self.x, self.top - dp(3)
            size: self.width, dp(3)
            texture: app.grad
    Widget
    Label:
        text: app.ar('تصميم عمر كريم')
        bold: True
        font_size: sp(14)
        color: app.c_primary
        size_hint_x: None
        width: self.texture_size[0]
    MDIcon:
        icon: 'pencil-ruler'
        theme_text_color: 'Custom'
        text_color: app.c_accent
        font_size: sp(20)
        size_hint_x: None
        width: dp(24)
        pos_hint: {'center_y': .5}
    Widget

<HomeScreen>:
    BoxLayout:
        orientation: 'vertical'
        canvas.before:
            Color:
                rgba: app.c_bg
            Rectangle:
                pos: self.pos
                size: self.size
        BoxLayout:
            orientation: 'vertical'
            size_hint_y: None
            height: dp(258)
            padding: dp(14), dp(10), dp(14), dp(16)
            spacing: dp(10)
            canvas.before:
                Color:
                    rgba: 1, 1, 1, 1
                RoundedRectangle:
                    pos: self.pos
                    size: self.size
                    radius: [0, 0, dp(30), dp(30)]
                    texture: app.hero
                Color:
                    rgba: 1, 1, 1, .07
                Ellipse:
                    pos: self.x - dp(70), self.top - dp(150)
                    size: dp(220), dp(220)
                Ellipse:
                    pos: self.right - dp(90), self.y + dp(40)
                    size: dp(150), dp(150)
            BoxLayout:
                size_hint_y: None
                height: dp(48)
                spacing: dp(8)
                WhiteIcon:
                    icon: 'cloud-sync-outline'
                    on_release: app.backup_menu()
                WhiteIcon:
                    id: depts_btn
                    icon: 'folder-multiple-outline'
                    on_release: app.switch('depts')
                BoxLayout:
                    orientation: 'vertical'
                    Label:
                        text: app.ar('أرشيف الكتب')
                        bold: True
                        font_size: sp(23)
                        color: 1, 1, 1, 1
                        halign: 'right'
                        valign: 'middle'
                        text_size: self.size
                    Label:
                        text: app.ar('كل كتبك بمكان واحد')
                        font_size: sp(12.5)
                        color: 1, 1, 1, .8
                        halign: 'right'
                        valign: 'top'
                        text_size: self.size
                        size_hint_y: None
                        height: dp(20)
                IconBadge:
                    accent: 1, 1, 1, .22
                    icon: 'archive-outline'
            BoxLayout:
                size_hint_y: None
                height: dp(72)
                spacing: dp(10)
                StatChip:
                    id: st_i
                    icon: 'paperclip'
                    label: 'المرفقات'
                StatChip:
                    id: st_l
                    icon: 'file-document-multiple-outline'
                    label: 'الكتب'
            Widget:
                size_hint_y: None
                height: dp(2)
            RelativeLayout:
                size_hint_y: None
                height: dp(52)
                ArabicInput:
                    id: search
                    hint_raw: 'ابحث بعنوان الكتاب...'
                    padding: [dp(14), max(0, (self.height - self.line_height) / 2.0), dp(44), 0]
                    on_raw: root.refresh()
                MDIcon:
                    icon: 'magnify'
                    theme_text_color: 'Custom'
                    text_color: app.c_primary
                    font_size: sp(24)
                    size_hint: None, None
                    size: dp(28), dp(28)
                    pos: self.parent.width - dp(38), dp(12)
        BoxLayout:
            size_hint_y: None
            height: dp(40)
            padding: dp(20), dp(8), dp(20), 0
            Widget
            Label:
                text: app.ar('الكتب')
                bold: True
                font_size: sp(16)
                color: app.c_text
                size_hint_x: None
                width: self.texture_size[0]
        ScrollView:
            id: scroll
            do_scroll_x: False
            on_scroll_y: root.on_scroll(self)
            MDBoxLayout:
                id: box
                orientation: 'vertical'
                adaptive_height: True
                padding: dp(14), dp(6), dp(14), dp(96)
                spacing: dp(12)
        Footer
    EmptyLabel:
        id: empty
    AppFab:
        pos: dp(18), dp(60)
        on_release: app.new_letter(direct=True)

<DeptScreen>:
    BoxLayout:
        orientation: 'vertical'
        canvas.before:
            Color:
                rgba: app.c_bg
            Rectangle:
                pos: self.pos
                size: self.size
        TopBar:
            Widget:
                size_hint_x: None
                width: dp(4)
            BarTitle:
                text: app.ar('الدوائر')
            MDIcon:
                icon: 'folder-open'
                theme_text_color: 'Custom'
                text_color: hx('#FDE68A')
                size_hint_x: None
                width: dp(30)
                pos_hint: {'center_y': .5}
            WhiteIcon:
                icon: 'arrow-right'
                on_release: app.go_back()
        BoxLayout:
            size_hint_y: None
            height: dp(70)
            padding: dp(14), dp(10)
            RelativeLayout:
                ArabicInput:
                    id: search
                    hint_raw: 'ابحث عن دائرة...'
                    padding: [dp(14), max(0, (self.height - self.line_height) / 2.0), dp(44), 0]
                    on_raw: root.refresh()
                MDIcon:
                    icon: 'magnify'
                    theme_text_color: 'Custom'
                    text_color: app.c_primary
                    font_size: sp(24)
                    size_hint: None, None
                    size: dp(28), dp(28)
                    pos: self.parent.width - dp(38), (self.parent.height - dp(28)) / 2
        ScrollView:
            do_scroll_x: False
            MDBoxLayout:
                id: box
                orientation: 'vertical'
                adaptive_height: True
                padding: dp(14), dp(4), dp(14), dp(96)
                spacing: dp(12)
    EmptyLabel:
        id: empty
    AppFab:
        pos: dp(18), dp(22)
        on_release: root.add_dept()

<LettersScreen>:
    BoxLayout:
        orientation: 'vertical'
        canvas.before:
            Color:
                rgba: app.c_bg
            Rectangle:
                pos: self.pos
                size: self.size
        TopBar:
            Widget:
                size_hint_x: None
                width: dp(4)
            BarTitle:
                text: app.ar(root.dept_name)
            MDIcon:
                icon: 'folder-open'
                theme_text_color: 'Custom'
                text_color: hx('#FDE68A')
                size_hint_x: None
                width: dp(30)
                pos_hint: {'center_y': .5}
            WhiteIcon:
                icon: 'arrow-right'
                on_release: app.go_back()
        BoxLayout:
            size_hint_y: None
            height: dp(70)
            padding: dp(14), dp(10)
            RelativeLayout:
                ArabicInput:
                    id: search
                    hint_raw: 'ابحث بالعنوان أو صاحب الشأن...'
                    padding: [dp(14), max(0, (self.height - self.line_height) / 2.0), dp(44), 0]
                    on_raw: root.refresh()
                MDIcon:
                    icon: 'magnify'
                    theme_text_color: 'Custom'
                    text_color: app.c_primary
                    font_size: sp(24)
                    size_hint: None, None
                    size: dp(28), dp(28)
                    pos: self.parent.width - dp(38), (self.parent.height - dp(28)) / 2
        ScrollView:
            do_scroll_x: False
            MDBoxLayout:
                id: box
                orientation: 'vertical'
                adaptive_height: True
                padding: dp(14), dp(4), dp(14), dp(96)
                spacing: dp(12)
    EmptyLabel:
        id: empty
    AppFab:
        pos: dp(18), dp(22)
        on_release: app.new_letter()

<Section@MDBoxLayout>:
    orientation: 'vertical'
    adaptive_height: True
    padding: dp(14)
    spacing: dp(8)
    canvas.before:
        Color:
            rgba: 1, 1, 1, 1
        RoundedRectangle:
            pos: self.pos
            size: self.size
            radius: [dp(20)]

<LetterScreen>:
    BoxLayout:
        orientation: 'vertical'
        canvas.before:
            Color:
                rgba: app.c_bg
            Rectangle:
                pos: self.pos
                size: self.size
        TopBar:
            WhiteIcon:
                icon: 'share-variant'
                on_release: root.share()
            BarTitle:
                id: hdr
            WhiteIcon:
                icon: 'arrow-right'
                on_release: root.try_close()
        ScrollView:
            do_scroll_x: False
            MDBoxLayout:
                orientation: 'vertical'
                adaptive_height: True
                padding: dp(14)
                spacing: dp(14)
                Section:
                    RLabel:
                        text: app.ar('عنوان الكتاب')
                        bold: True
                        color: app.c_primary
                    ArabicInput:
                        id: title
                        size_hint_y: None
                        height: dp(50)
                        hint_raw: 'مثال: كتاب رقم 125 بخصوص...'
                    RLabel:
                        text: app.ar('اسم صاحب الشأن') if root.show_owner else ''
                        bold: True
                        color: app.c_primary
                        height: dp(26) if root.show_owner else 0
                        opacity: 1 if root.show_owner else 0
                    ArabicInput:
                        id: owner
                        size_hint_y: None
                        height: dp(50) if root.show_owner else 0
                        opacity: 1 if root.show_owner else 0
                        disabled: not root.show_owner
                        hint_raw: 'الاسم الكامل'
                    RLabel:
                        id: date_lbl
                        color: app.c_muted
                        font_size: sp(13)
                Section:
                    BoxLayout:
                        size_hint_y: None
                        height: dp(30)
                        RLabel:
                            id: img_count
                            bold: True
                            color: app.c_text
                            height: dp(30)
                        MDIcon:
                            icon: 'paperclip'
                            theme_text_color: 'Custom'
                            text_color: app.c_accent
                            size_hint_x: None
                            width: dp(28)
                            pos_hint: {'center_y': .5}
                    BoxLayout:
                        size_hint_y: None
                        height: dp(48)
                        spacing: dp(10)
                        ActionBtn:
                            text: 'ملف Word / PDF'
                            bg: app.c_primary
                            height: dp(46)
                            pos_hint: {'center_y': .5}
                            on_release: root.add_docs()
                        ActionBtn:
                            text: 'إضافة صور'
                            bg: app.c_accent
                            height: dp(46)
                            pos_hint: {'center_y': .5}
                            on_release: root.add_images()
                    Label:
                        id: busy
                        size_hint_y: None
                        height: 0
                        bold: True
                        color: app.c_accent
                        font_size: sp(15)
                    GridLayout:
                        id: grid
                        cols: 3
                        spacing: dp(8)
                        size_hint_y: None
                        height: self.minimum_height
                    RLabel:
                        id: no_imgs
                        halign: 'center'
                        color: app.c_muted
        BoxLayout:
            size_hint_y: None
            height: dp(78)
            padding: dp(14), dp(12)
            spacing: dp(10)
            canvas.before:
                Color:
                    rgba: 1, 1, 1, 1
                Rectangle:
                    pos: self.pos
                    size: self.size
            ActionBtn:
                text: 'مشاركة'
                bg: app.c_sky
                size_hint_x: .45
                on_release: root.share()
            ActionBtn:
                text: 'حفظ'
                use_grad: True
                on_release: root.save()

<ViewerScreen>:
    canvas.before:
        Color:
            rgba: .04, .05, .12, 1
        Rectangle:
            pos: self.pos
            size: self.size
    BoxLayout:
        orientation: 'vertical'
        TopBar:
            WhiteIcon:
                icon: 'share-variant'
                on_release: root.share_current()
            Label:
                id: counter
                color: 1, 1, 1, 1
                bold: True
                font_size: sp(16)
                halign: 'center'
                valign: 'middle'
                text_size: self.size
            WhiteIcon:
                icon: 'arrow-right'
                on_release: app.go_back()
        StencilView:
            id: stage
            ZoomScatter:
                id: sc
                size: stage.size
                pos: stage.pos
                Image:
                    id: img
                    size: sc.size
                    fit_mode: 'contain'
                    nocache: True
        BoxLayout:
            size_hint_y: None
            height: dp(64)
            padding: dp(10), 0
            WhiteIcon:
                icon: 'chevron-left'
                icon_size: sp(34)
                on_release: root.step(1)
            Label:
                text: app.ar('نقرتان للتكبير')
                color: .72, .76, .88, 1
                font_size: sp(13)
            WhiteIcon:
                icon: 'chevron-right'
                icon_size: sp(34)
                on_release: root.step(-1)
'''


# ---------------------------------------------------------------- التطبيق
class ArchiveApp(MDApp):
    def build(self):
        self.title = 'أرشيف الكتب'
        self.theme_cls.primary_palette = 'Indigo'
        self.theme_cls.theme_style = 'Light'
        if os.path.exists(os.path.join(HERE, 'icon.png')):
            self.icon = os.path.join(HERE, 'icon.png')
        self.c_primary = hx('#4F46E5')
        self.c_sky = hx('#0EA5E9')
        self.c_accent = hx('#F97316')
        self.c_violet, self.c_pink = self.c_primary, self.c_accent
        self.c_red = hx('#EF4444')
        self.c_bg = hx('#EEF2F9')
        self.c_text = hx('#0F172A')
        self.c_sub = hx('#475569')
        self.c_muted = hx('#94A3B8')
        self.c_pdf = hx('#E11D48')
        self.c_word = hx('#2563EB')
        self.grad = gradient('#06B6D4', '#4F46E5')
        self.hero = gradient3('#312E81', '#4F46E5', '#06B6D4')
        Window.softinput_mode = 'below_target'

        self.img_dir = os.path.join(self.user_data_dir, 'images')
        os.makedirs(self.img_dir, exist_ok=True)
        self.db = DB(os.path.join(self.user_data_dir, 'archive.db'))
        self._pick_screen = None
        self.chooser = None

        Builder.load_string(KV)
        sm = ScreenManager(transition=SlideTransition(duration=.18))
        self.letter_from = 'home'
        sm.add_widget(HomeScreen(name='home'))
        sm.add_widget(DeptScreen(name='depts'))
        sm.add_widget(LettersScreen(name='letters'))
        sm.add_widget(LetterScreen(name='letter'))
        sm.add_widget(ViewerScreen(name='viewer'))
        Window.bind(on_keyboard=self._on_key)
        return sm

    def on_start(self):
        self.root.get_screen('home').refresh()
        if platform == 'android':
            self.chooser = Chooser(self._on_chosen)

    def on_pause(self):
        return True

    # ---- أدوات
    def ar(self, text):
        return ar(text)

    def card_title(self, text, two_lines):
        return card_title(text, two_lines)

    def accent_for(self, dept_id):
        return hx(ACCENTS[int(dept_id) % len(ACCENTS)])

    def path(self, name):
        return os.path.join(self.img_dir, name)

    def remove_files(self, names):
        for n in set(filter(None, names)):
            try:
                os.remove(self.path(n))
            except OSError:
                pass

    # ---- التنقل
    def switch(self, name, forward=True):
        self.root.transition.direction = 'right' if forward else 'left'
        self.root.current = name

    def open_dept(self, dept_id, name):
        s = self.root.get_screen('letters')
        s.dept_id, s.dept_name = int(dept_id), name
        s.ids.search.set_raw('')
        self.switch('letters')

    def _show_letter(self, dept_id, letter_id):
        if self.root.current in ('home', 'letters'):
            self.letter_from = self.root.current
        self.root.get_screen('letter').load(dept_id, letter_id)
        self.switch('letter')

    def open_letter(self, letter_id):
        r = self.db.get_letter(int(letter_id))
        if r:
            self._show_letter(r['dept_id'], r['id'])

    def new_letter(self, direct=False):
        self._show_letter(None if direct else self.root.get_screen('letters').dept_id, None)

    def open_viewer(self, paths, idx):
        self.root.get_screen('viewer').show(paths, idx)
        self.switch('viewer')

    def go_back(self):
        cur = self.root.current
        if cur == 'viewer':
            self.switch('letter', forward=False)
        elif cur == 'letter':
            self.root.get_screen('letter').try_close()
        elif cur == 'letters':
            self.switch('depts', forward=False)
        elif cur == 'depts':
            self.switch('home', forward=False)
        else:
            return False
        return True

    def _on_key(self, window, key, *args):
        if key == 27:              # زر الرجوع في أندرويد / Esc
            return self.go_back()
        return False

    # ---- الحوارات
    def _align_dialog(self, dlg):
        for key in ('title', 'text'):
            try:
                dlg.ids[key].halign = 'right'
            except Exception:
                pass

    def ask_text(self, title, initial, hint, on_ok):
        field = ArabicInput(size_hint_y=None, height=dp(50), hint_raw=hint)
        field.set_raw(initial)
        box = MDBoxLayout(orientation='vertical', size_hint_y=None, height=dp(62),
                          padding=(0, dp(6), 0, dp(6)))
        box.add_widget(field)

        def submit(*a):
            val = field.raw.strip()
            if not val:
                show_toast('الحقل فارغ')
                return
            dlg.dismiss()
            on_ok(val)

        field.bind(on_text_validate=submit)
        dlg = MDDialog(title=ar(title), type='custom', content_cls=box, buttons=[
            MDFlatButton(text=ar('إلغاء'), on_release=lambda *a: dlg.dismiss()),
            MDRaisedButton(text=ar('حفظ'), md_bg_color=self.c_violet, on_release=submit)])
        self._align_dialog(dlg)
        dlg.open()
        Clock.schedule_once(lambda dt: setattr(field, 'focus', True), .35)

    def confirm(self, title, text, on_ok, ok_text='حذف'):
        def go(*a):
            dlg.dismiss()
            on_ok()
        dlg = MDDialog(title=ar(title), text=ar_lines(text), buttons=[
            MDFlatButton(text=ar('إلغاء'), on_release=lambda *a: dlg.dismiss()),
            MDRaisedButton(text=ar(ok_text), md_bg_color=self.c_red, on_release=go)])
        self._align_dialog(dlg)
        dlg.open()

    # ---- اختيار الصور والملفات
    def pick_files(self, screen, mode):
        self._pick_screen, self._pick_mode = screen, mode
        if platform == 'android':
            # application/* يشمل PDF و Word بنوعيه
            self.chooser.choose_content('image/*' if mode == 'img' else 'application/*',
                                        multiple=True)
        else:
            self._desktop_picker(screen, mode)

    def _on_chosen(self, uri_list):
        if uri_list and getattr(self, '_pick_mode', '') == 'restore':
            self._pick_mode = ''
            threading.Thread(target=self._fetch_restore, args=(uri_list[0],), daemon=True).start()
            return
        if uri_list and self._pick_screen is not None:
            self._run_import(self._pick_screen, uris=uri_list,
                             mode=getattr(self, '_pick_mode', 'img'))

    def _desktop_picker(self, screen, mode='img'):
        from kivy.uix.popup import Popup
        from kivy.uix.filechooser import FileChooserIconView
        exts = {'img': IMG_EXTS, 'restore': ('.zip',)}.get(mode, tuple(DOC_EXTS))
        pats = ['*' + e for e in exts]
        fc = FileChooserIconView(path=os.path.expanduser('~'), multiselect=(mode != 'restore'),
                                 filters=pats + [p.upper() for p in pats])
        lay = BoxLayout(orientation='vertical', spacing=dp(6))
        lay.add_widget(fc)
        row = BoxLayout(size_hint_y=None, height=dp(48), spacing=dp(8))
        pop = Popup(title=ar({'img': 'اختر الصور', 'restore': 'اختر ملف النسخة الاحتياطية'}
                             .get(mode, 'اختر ملفات Word أو PDF')),
                    title_align='right', content=lay,
                    size_hint=(.95, .95))

        def ok(*a):
            sel = list(fc.selection)
            pop.dismiss()
            if sel:
                if mode == 'restore':
                    self._ask_restore(sel[0], temp=False)
                else:
                    self._run_import(screen, paths=sel, mode=mode)
        row.add_widget(MDFlatButton(text=ar('إلغاء'), on_release=lambda *a: pop.dismiss()))
        row.add_widget(MDRaisedButton(text=ar('إضافة المحدد'), on_release=ok))
        lay.add_widget(row)
        pop.open()

    def _run_import(self, screen, uris=None, paths=None, mode='img'):
        Clock.schedule_once(lambda dt: screen.set_busy(True))

        def work():
            done, temps, srcs = [], [], list(paths or [])
            try:
                if uris:
                    ss = SharedStorage()
                    for u in uris:
                        try:
                            p = ss.copy_from_shared(u)
                            if p:
                                srcs.append(p)
                                temps.append(p)
                        except Exception as e:
                            print('copy failed:', e)
                for s in srcs:
                    try:
                        done.append(import_any(s, self.img_dir, mode))
                    except Exception as e:
                        print('import failed:', s, e)
                for t in temps:
                    try:
                        os.remove(t)
                    except OSError:
                        pass
            finally:
                if platform == 'android':
                    try:
                        from jnius import detach
                        detach()
                    except Exception:
                        pass
                total = max(len(srcs), len(uris or []))
                Clock.schedule_once(lambda dt: screen.add_imported(done, total, mode))

        threading.Thread(target=work, daemon=True).start()

    # ---- فتح ومشاركة ملفات Word و PDF
    def doc_actions(self, name, orig):
        def act(share):
            dlg.dismiss()
            self.open_doc(name, orig, share)
        dlg = MDDialog(title=ar(orig), buttons=[
            MDFlatButton(text=ar('مشاركة'), on_release=lambda *a: act(True)),
            MDRaisedButton(text=ar('فتح'), md_bg_color=self.c_violet,
                           on_release=lambda *a: act(False))])
        self._align_dialog(dlg)
        dlg.open()

    def open_doc(self, name, orig, share=False):
        path = self.path(name)
        ext = os.path.splitext(name)[1].lower()
        mime = MIMES.get(ext, '*/*')
        if platform != 'android':
            import subprocess
            import sys
            try:
                if sys.platform.startswith('win'):
                    os.startfile(path)
                elif sys.platform == 'darwin':
                    subprocess.Popen(['open', path])
                else:
                    subprocess.Popen(['xdg-open', path])
            except Exception:
                show_toast('تعذر فتح الملف')
            return
        try:
            uri = self._shared_uri(path, orig, ext)
            if share:
                from androidstorage4kivy import ShareSheet
                ShareSheet().share_file(uri)
                return
            from jnius import autoclass
            Intent = autoclass('android.content.Intent')
            String = autoclass('java.lang.String')
            PythonActivity = autoclass('org.kivy.android.PythonActivity')
            intent = Intent(Intent.ACTION_VIEW)
            intent.setDataAndType(uri, mime)
            intent.addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            PythonActivity.mActivity.startActivity(
                Intent.createChooser(intent, String('فتح الملف')))
        except Exception as e:
            print('open doc failed:', e)
            show_toast('لا يوجد تطبيق لفتح هذا الملف — ثبّت قارئ PDF أو Word')

    def _shared_uri(self, path, orig, ext):
        """نسخ الملف إلى Documents باسمه الأصلي مرة واحدة في الجلسة للحصول على رابط يفتحه تطبيق آخر."""
        cache = getattr(self, '_uri_cache', None)
        if cache is None:
            cache = self._uri_cache = {}
        key = (path, os.path.getmtime(path), orig)
        if key in cache:
            return cache[key]
        import shutil
        base = os.path.splitext(orig)[0] or 'file'
        safe = ''.join(c for c in base if c not in '\\/:*?"<>|') + ext
        tmp_dir = os.path.join(self.user_data_dir, 'share_tmp')
        os.makedirs(tmp_dir, exist_ok=True)
        tmp = os.path.join(tmp_dir, safe)
        shutil.copyfile(path, tmp)
        try:
            uri = SharedStorage().copy_to_shared(tmp)
        finally:
            try:
                os.remove(tmp)
            except OSError:
                pass
        if uri:
            cache[key] = uri
        return uri

    # ---- مشاركة الكتاب
    def share_letter(self, items, title, owner, dept):
        """مشاركة كتاب كامل: ملف PDF واحد من صوره، أو الصور والملفات كما هي."""
        imgs = [it for it in items if it['kind'] == 'img']
        docs = [it for it in items if it['kind'] != 'img']
        if not items:
            show_toast('لا توجد مرفقات للمشاركة')
            return
        lines = ['الكتاب: ' + (title or '-')]
        if owner:
            lines.append('صاحب الشأن: ' + owner)
        if dept:
            lines.append('الدائرة: ' + dept)
        text = '\n'.join(lines)
        base = safe_name(title)

        files = []
        n = 0
        for it in items:
            if it['kind'] == 'img':
                n += 1
                files.append((self.path(it['file']), '%s - %d.jpg' % (base, n)))
            else:
                ext = os.path.splitext(it['file'])[1].lower()
                orig = os.path.splitext(it['orig'] or '')[0] or base
                files.append((self.path(it['file']), safe_name(orig) + ext))

        if not imgs:                       # ملفات فقط: لا حاجة للسؤال
            self.share_paths(files, text)
            return

        def go(kind):
            dlg.dismiss()
            if kind == 'pdf':
                self.share_pdf([self.path(it['file']) for it in imgs], base, text,
                               extra=[f for f in files if not f[1].endswith('.jpg')])
            else:
                self.share_paths(files, text)

        msg = 'الكتاب فيه %d صورة' % len(imgs)
        if docs:
            msg += ' و %d ملف' % len(docs)
        msg += '.\nملف PDF يجمع الصور بالترتيب في ملف واحد مناسب للطباعة والإرسال.'
        dlg = MDDialog(
            title=ar('مشاركة الكتاب'), text=ar_lines(msg),
            buttons=[
                MDFlatButton(text=ar('إلغاء'), on_release=lambda *a: dlg.dismiss()),
                MDRaisedButton(text=ar('الصور'), md_bg_color=self.c_sky,
                               on_release=lambda *a: go('files')),
                MDRaisedButton(text=ar('ملف PDF'), md_bg_color=self.c_primary,
                               on_release=lambda *a: go('pdf'))])
        self._align_dialog(dlg)
        dlg.open()

    def share_pdf(self, img_paths, base, text, extra=()):
        show_toast('جاري تجهيز ملف PDF...')

        def work():
            out, err = None, None
            try:
                from PIL import Image as PImage
                tmp_dir = os.path.join(self.user_data_dir, 'share_tmp')
                os.makedirs(tmp_dir, exist_ok=True)
                out = os.path.join(tmp_dir, base + '.pdf')
                pages = []
                for p in img_paths:
                    im = PImage.open(p)
                    if im.mode != 'RGB':
                        im = im.convert('RGB')
                    if max(im.size) > 2200:        # حجم مناسب للإرسال مع وضوح القراءة
                        im.thumbnail((2200, 2200))
                    pages.append(im)
                pages[0].save(out, 'PDF', save_all=True, append_images=pages[1:],
                              resolution=200.0)
            except Exception as e:
                err = str(e)
                print('pdf failed:', e)
            Clock.schedule_once(lambda dt: self._pdf_ready(out, err, base, text, extra))
        threading.Thread(target=work, daemon=True).start()

    def _pdf_ready(self, out, err, base, text, extra):
        if err or not out:
            show_toast('تعذر إنشاء ملف PDF')
            return
        if platform != 'android':
            import shutil
            final = os.path.join(os.path.expanduser('~'), os.path.basename(out))
            shutil.move(out, final)
            show_toast('حُفظ الملف في: ' + final)
            return
        self.share_paths([(out, base + '.pdf')] + list(extra), text, temp=[out])

    def share_paths(self, files, ar_text='', temp=()):
        """files = [(المسار الداخلي, الاسم الظاهر)] — نسخها للتخزين المشترك ثم فتح قائمة المشاركة."""
        if platform != 'android':
            show_toast('المشاركة متاحة على الهاتف')
            return

        def work():
            uris = []
            try:
                for path, name in files:
                    try:
                        u = self._shared_uri(path, name, os.path.splitext(name)[1].lower())
                        if u:
                            uris.append(u)
                    except Exception as e:
                        print('share copy failed:', name, e)
            finally:
                for t in temp:
                    try:
                        os.remove(t)
                    except OSError:
                        pass
                try:
                    from jnius import detach
                    detach()
                except Exception:
                    pass
            exts = {os.path.splitext(n)[1].lower() for _, n in files}
            if exts <= {'.jpg', '.jpeg', '.png'}:
                mime = 'image/*'
            elif exts == {'.pdf'}:
                mime = 'application/pdf'
            else:
                mime = '*/*'
            Clock.schedule_once(lambda dt: self._fire_share(uris, mime, ar_text))
        threading.Thread(target=work, daemon=True).start()

    def _fire_share(self, uris, mime, text):
        if not uris:
            show_toast('تعذرت المشاركة')
            return
        try:
            from jnius import autoclass, cast
            Intent = autoclass('android.content.Intent')
            ArrayList = autoclass('java.util.ArrayList')
            String = autoclass('java.lang.String')
            PythonActivity = autoclass('org.kivy.android.PythonActivity')
            if len(uris) == 1:
                intent = Intent(Intent.ACTION_SEND)
                intent.putExtra(Intent.EXTRA_STREAM, cast('android.os.Parcelable', uris[0]))
            else:
                intent = Intent(Intent.ACTION_SEND_MULTIPLE)
                lst = ArrayList()
                for u in uris:
                    lst.add(u)
                intent.putParcelableArrayListExtra(Intent.EXTRA_STREAM, lst)
            intent.setType(mime)
            if text:
                intent.putExtra(Intent.EXTRA_TEXT, cast('java.lang.CharSequence', String(text)))
            intent.addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            PythonActivity.mActivity.startActivity(
                Intent.createChooser(intent, cast('java.lang.CharSequence',
                                                  String('مشاركة الكتاب'))))
        except Exception as e:
            print('share intent failed, fallback:', e)
            try:
                from androidstorage4kivy import ShareSheet
                if len(uris) == 1:
                    ShareSheet().share_file(uris[0])
                else:
                    ShareSheet().share_file_list(uris)
            except Exception as e2:
                print('share failed:', e2)
                show_toast('تعذرت المشاركة')

    # ---- النسخ الاحتياطي والاستعادة
    def backup_menu(self):
        def go(fn):
            dlg.dismiss()
            fn()
        dlg = MDDialog(
            title=ar('النسخ الاحتياطي'),
            text=ar_lines('احفظ كل الدوائر والكتب والصور والملفات في ملف واحد، '
                          'واحتفظ به خارج الهاتف (واتساب أو Drive).\n'
                          'الاستعادة تستبدل البيانات الحالية بمحتوى النسخة.'),
            buttons=[
                MDFlatButton(text=ar('استعادة نسخة'), on_release=lambda *a: go(self.pick_restore)),
                MDRaisedButton(text=ar('إنشاء نسخة احتياطية'), md_bg_color=self.c_violet,
                               on_release=lambda *a: go(self.make_backup))])
        self._align_dialog(dlg)
        dlg.open()

    def make_backup(self):
        show_toast('جاري إنشاء النسخة الاحتياطية...')
        threading.Thread(target=self._backup_worker, daemon=True).start()

    def _backup_worker(self):
        import zipfile
        uri, err, out = None, None, None
        tmp_dir = os.path.join(self.user_data_dir, 'backup_tmp')
        try:
            os.makedirs(tmp_dir, exist_ok=True)
            stamp = datetime.now().strftime('%Y-%m-%d_%H%M')
            out = os.path.join(tmp_dir, 'BookArchive-backup_%s.zip' % stamp)
            snap = os.path.join(tmp_dir, 'archive.db')
            # نسخة متسقة من قاعدة البيانات حتى لو كانت مفتوحة
            src = sqlite3.connect(os.path.join(self.user_data_dir, 'archive.db'))
            dst = sqlite3.connect(snap)
            src.backup(dst)
            dst.close()
            src.close()
            with zipfile.ZipFile(out, 'w') as z:
                z.write(snap, 'archive.db', compress_type=zipfile.ZIP_DEFLATED)
                for n in sorted(os.listdir(self.img_dir)):
                    z.write(os.path.join(self.img_dir, n), 'images/' + n,
                            compress_type=zipfile.ZIP_STORED)
            os.remove(snap)
            if platform == 'android':
                uri = SharedStorage().copy_to_shared(out)
                if not uri:
                    raise RuntimeError('copy_to_shared failed')
            else:
                import shutil
                final = os.path.join(os.path.expanduser('~'), os.path.basename(out))
                shutil.copyfile(out, final)
                out = final
        except Exception as e:
            err = str(e)
            print('backup failed:', e)
        finally:
            if platform == 'android':
                try:
                    if out and os.path.exists(out):
                        os.remove(out)
                except OSError:
                    pass
                try:
                    from jnius import detach
                    detach()
                except Exception:
                    pass
        Clock.schedule_once(lambda dt: self._backup_done(err, uri, out))

    def _backup_done(self, err, uri, path):
        if err:
            show_toast('تعذر إنشاء النسخة الاحتياطية')
            return
        where = ('مجلد Documents' if platform == 'android' else path)
        buttons = [MDFlatButton(text=ar('تم'), on_release=lambda *a: dlg.dismiss())]
        if uri is not None:
            def share(*a):
                dlg.dismiss()
                try:
                    from androidstorage4kivy import ShareSheet
                    ShareSheet().share_file(uri)
                except Exception as e:
                    print('share failed:', e)
                    show_toast('تعذرت المشاركة')
            buttons.insert(0, MDRaisedButton(text=ar('مشاركة النسخة'), md_bg_color=self.c_violet,
                                             on_release=share))
        dlg = MDDialog(title=ar('تم حفظ النسخة الاحتياطية'),
                       text=ar_lines('حُفظت في: ' + where + '\nيُفضّل إرسالها إلى واتساب أو Drive '
                                     'للاحتفاظ بها خارج الهاتف.'),
                       buttons=buttons)
        self._align_dialog(dlg)
        dlg.open()

    def pick_restore(self):
        self._pick_mode = 'restore'
        if platform == 'android':
            self.chooser.choose_content('*/*', multiple=False)
        else:
            self._desktop_picker(None, 'restore')

    def _fetch_restore(self, uri):
        path = None
        try:
            path = SharedStorage().copy_from_shared(uri)
        except Exception as e:
            print('restore copy failed:', e)
        finally:
            try:
                from jnius import detach
                detach()
            except Exception:
                pass
        Clock.schedule_once(lambda dt: self._ask_restore(path, temp=True))

    def _ask_restore(self, path, temp):
        import zipfile
        ok = False
        try:
            with zipfile.ZipFile(path) as z:
                ok = 'archive.db' in z.namelist()
        except Exception:
            ok = False
        if not ok:
            if temp and path:
                try:
                    os.remove(path)
                except OSError:
                    pass
            show_toast('هذا ليس ملف نسخة احتياطية لأرشيف الكتب')
            return

        def cancel():
            if temp:
                try:
                    os.remove(path)
                except OSError:
                    pass

        def go(*a):
            dlg.dismiss()
            self._do_restore(path, temp)

        def no(*a):
            dlg.dismiss()
            cancel()
        dlg = MDDialog(title=ar('استعادة النسخة الاحتياطية؟'),
                       text=ar_lines('سيتم استبدال كل البيانات الحالية بمحتوى النسخة.'),
                       buttons=[MDFlatButton(text=ar('إلغاء'), on_release=no),
                                MDRaisedButton(text=ar('استعادة'), md_bg_color=self.c_red,
                                               on_release=go)])
        self._align_dialog(dlg)
        dlg.open()

    def _do_restore(self, path, temp):
        import zipfile
        import shutil
        work = os.path.join(self.user_data_dir, 'restore_tmp')
        db_path = os.path.join(self.user_data_dir, 'archive.db')
        try:
            shutil.rmtree(work, ignore_errors=True)
            os.makedirs(os.path.join(work, 'images'))
            with zipfile.ZipFile(path) as z:
                for n in z.namelist():
                    base = os.path.basename(n)
                    if n == 'archive.db':
                        z.extract(n, work)
                    elif n.startswith('images/') and base and '..' not in n:
                        with z.open(n) as srcf, open(os.path.join(work, 'images', base), 'wb') as dstf:
                            shutil.copyfileobj(srcf, dstf)
            # التحقق من أن القاعدة سليمة قبل الاستبدال
            chk = sqlite3.connect(os.path.join(work, 'archive.db'))
            chk.execute('SELECT COUNT(*) FROM depts').fetchone()
            chk.close()
            self.db.con.close()
            if os.path.exists(db_path):
                shutil.copyfile(db_path, db_path + '.before_restore')
            shutil.move(os.path.join(work, 'archive.db'), db_path)
            shutil.rmtree(self.img_dir, ignore_errors=True)
            shutil.move(os.path.join(work, 'images'), self.img_dir)
            show_toast('تمت الاستعادة بنجاح')
        except Exception as e:
            print('restore failed:', e)
            show_toast('تعذرت الاستعادة — الملف تالف')
        finally:
            shutil.rmtree(work, ignore_errors=True)
            if temp:
                try:
                    os.remove(path)
                except OSError:
                    pass
            os.makedirs(self.img_dir, exist_ok=True)
            self.db = DB(db_path)
            self.root.get_screen('home').refresh()
            self.switch('home', forward=False)


if __name__ == '__main__':
    ArchiveApp().run()
