;;; ============================================================================
;;; BatchTitleBlockPanel.lsp — macOS 版 AutoCAD 图框属性可视化面板批量修改与打印工具
;;; ============================================================================
;;; 功能特点:
;;;   1. 批量获取选中图框块的【图号】【图名】【工程名】【图纸规格】【日期】
;;;      （支持框选自动排序或逐个点选）。
;;;   2. 弹出可视化 DCL 面板，集中列表完整展示所有图框的核心属性及修改标记 (*)。
;;;   3. 在面板中可直接修改任意图框的 5 项属性（图名框回车自动保存并跳到下一张）。
;;;   4. 支持【工程名】【图纸规格】【日期】一键「全部应用」或「向下应用」：
;;;      - 图纸规格提供常用图幅快捷选择（A0~A4 及加长图幅），亦支持手工输入；
;;;      - 日期支持一键填入当前年月（YYYY.MM，如 2026.12）。
;;;   5. 支持【图名】与【工程名】字高手动修改（单张/全部应用）及【超框自动缩字】：
;;;      - 支持输入最大格宽或点击「图上量取」在图框上点选两点自动获取（按块比例自适应）；
;;;      - 超框时先压缩宽度因子（最低至 0.70），仍超出再按比例调小字高，自动保护下限。
;;;   6. 支持面板内调整顺序（上移/下移）、定位查看图框、还原当前行/还原全部、
;;;      【图号递增】（全部递增 / 从当前项向下递增）。
;;;   7. 内置【批量打印】子面板：
;;;      - 支持导出 PDF（默认 DWG To PDF.pc3、A3、monochrome.ctb）或直接发送到打印机；
;;;      - 支持按图纸规格（A0~A4）自动匹配纸张、自动横竖方向、自定义 PDF 命名与目录；
;;;      - 支持打印前自动将面板修改更新到图框，并可先试打当前张验证。
;;;   8. 全部属性与字号修改打包为单个 UNDO 编组，支持 Cmd+Z 一键撤销。
;;;
;;; 兼容性说明:
;;;   完全采用纯 AutoLISP (DXF entget/entnext/entmod/entupd + textbox + -PLOT)
;;;   + 外部 UTF-8 中文 DCL（自动回退内置纯 ASCII 临时 DCL），
;;;   不依赖 Windows ActiveX/COM (vl-load-com / vla-*)，原生兼容 AutoCAD for Mac。
;;;
;;; 命令:
;;;   GTBP - 打开图框属性批量修改与打印面板
;;; ============================================================================

;;; -------------------- 用户可自定义默认识别标记 --------------------
(setq *TBP-NO-TAGS*
  '("图号" "图纸编号" "编号" "DWGNO" "DWG_NO" "DRAWING_NO" "DRAWINGNO" "TH" "SHEETNO" "SHEET_NO" "NO")
)
(setq *TBP-NAME-TAGS*
  '("图名" "图纸名称" "图纸标题" "名称" "DWGNAME" "DWG_NAME" "DRAWING_NAME" "DRAWINGNAME" "TITLE" "TM" "SHEETNAME" "NAME")
)
(setq *TBP-PROJ-TAGS*
  '("工程名" "工程名称" "项目名称" "项目名" "工程项目" "PROJECT" "PROJECT_NAME" "PROJECTNAME" "PROJ_NAME" "PROJNAME" "PROJ" "GCMC" "XMMC")
)
(setq *TBP-SIZE-TAGS*
  '("图纸规格" "图幅" "规格" "图纸尺寸" "图幅规格" "图框规格" "纸型" "SIZE" "DWG_SIZE" "DWGSIZE" "PAPER_SIZE" "PAPERSIZE" "SHEET_SIZE" "SHEETSIZE" "FORMAT" "TF" "GG" "TZGG")
)
(setq *TBP-DATE-TAGS*
  '("日期" "出图日期" "设计日期" "制图日期" "版次日期" "年月" "时间" "DATE" "DWG_DATE" "DWGDATE" "ISSUE_DATE" "ISSUEDATE" "PLOT_DATE" "RQ" "CTRQ")
)
;; 常用图纸规格快捷下拉列表（第 0 项为占位提示）
(setq *TBP-SIZE-PRESETS*
  '("(选择图幅)" "A0" "A1" "A2" "A3" "A4" "A0+1/4" "A0+1/2" "A1+1/4" "A1+1/2" "A2+1/4" "A2+1/2")
)
;; 批量打印下拉预设
(setq *TBP-PLT-DEV-PRESETS*
  '("AutoCAD PDF (High Quality Print).pc3"
    "DWG To PDF.pc3"
    "AutoCAD PDF (General Documentation).pc3"
    "(自定义设备名)")
)
(setq *TBP-PLT-PAPER-PRESETS*
  '("ISO full bleed A3 (420.00 x 297.00 MM)"
    "ISO full bleed A1 (841.00 x 594.00 MM)"
    "ISO full bleed A2 (594.00 x 420.00 MM)"
    "ISO full bleed A4 (297.00 x 210.00 MM)"
    "ISO full bleed A0 (841.00 x 1189.00 MM)"
    "ISO A3 (420.00 x 297.00 MM)"
    "ISO A1 (841.00 x 594.00 MM)"
    "ISO A2 (594.00 x 420.00 MM)"
    "ISO A4 (297.00 x 210.00 MM)"
    "ISO A0 (841.00 x 1189.00 MM)"
    "(自定义纸张名)")
)
(setq *TBP-PLT-CTB-PRESETS*
  '("monochrome.ctb" "acad.ctb" "无(.)" "(自定义样式)")
)
(setq *TBP-PLT-SCALE-PRESETS*
  '("布满图纸(Fit)" "1=1" "1=50" "1=100" "1=200" "自定义")
)
;; 中文 DCL 面板与打印配置持久化文件路径（默认 nil 时自动从 AutoCAD 支持路径查找 .dcl，配置存放在 TEMPPREFIX）
;; 如未将 .dcl 放入 AutoCAD 支持路径，可在此手动填写绝对路径，例如 "/path/to/BatchTitleBlockPanel.dcl"
(setq *TBP-DCL-PATH* nil)
(setq *TBP-PLOT-CFG-PATH* nil)
;;; ------------------------------------------------------------------


;;; ============================================================================
;;; 会话级参数记忆（同一次 CAD 会话中自动记住上次设置的缩字格宽与打印配置）
;;; 加载新版 LISP 时通过 *TBP-CFG-VER* 自动刷新最新默认配置
;;; ============================================================================
(if (null *TBP-SESS-NAME-FIT*)   (setq *TBP-SESS-NAME-FIT*   "0"))
(if (null *TBP-SESS-NAME-MAXW*)  (setq *TBP-SESS-NAME-MAXW*  0.0))
(if (null *TBP-SESS-PROJ-FIT*)   (setq *TBP-SESS-PROJ-FIT*   "0"))
(if (null *TBP-SESS-PROJ-MAXW*)  (setq *TBP-SESS-PROJ-MAXW*  0.0))

(if (/= *TBP-CFG-VER* "2026.12.02-v5")
  (setq *TBP-CFG-VER*        "2026.12.02-v5"
        *TBP-PLT-SAVE*       "1"
        *TBP-PLT-FIXFONT*    0
        *TBP-PLT-SCOPE*      0
        *TBP-PLT-MODE*       0
        *TBP-PLT-DEV*        "AutoCAD PDF (High Quality Print).pc3"
        *TBP-PLT-AUTO-PAPER* "1"
        *TBP-PLT-PAPER*      "ISO full bleed A3 (420.00 x 297.00 MM)"
        *TBP-PLT-ORIENT*     0
        *TBP-PLT-SCALE-IDX*  0
        *TBP-PLT-SCALE-VAL*  "F"
        *TBP-PLT-CTB*        "monochrome.ctb"
        *TBP-PLT-LW*         "1"
        *TBP-PLT-VERBOSE*    "1"
        *TBP-PLT-NAME-RULE*  0
        *TBP-PLT-OVERWRITE*  "1")
)


;;; ============================================================================
;;; 字符串、数字解析、日期与列表辅助函数 (纯 AutoLISP)
;;; ============================================================================

(defun tbp:trim (s / len)
  (if (not s)
    ""
    (progn
      (while (and (> (strlen s) 0)
                  (member (substr s 1 1) '(" " "\t" "\r" "\n")))
        (setq s (substr s 2))
      )
      (while (and (> (setq len (strlen s)) 0)
                  (member (substr s len 1) '(" " "\t" "\r" "\n")))
        (setq s (substr s 1 (1- len)))
      )
      s
    )
  )
)

(defun tbp:is-digit (ch)
  (not (null (member ch '("0" "1" "2" "3" "4" "5" "6" "7" "8" "9"))))
)

;; 纯 AutoLISP 子串查找（区分大小写），找到返回 1-based 位置，否则 nil
(defun tbp:substr-pos (needle haystack / nlen hlen i found)
  (if (or (null needle) (null haystack))
    nil
    (progn
      (setq nlen (strlen needle)
            hlen (strlen haystack)
            i 1
            found nil)
      (if (= nlen 0)
        1
        (progn
          (while (and (not found) (<= (+ i nlen -1) hlen))
            (if (= (substr haystack i nlen) needle)
              (setq found i)
              (setq i (1+ i))
            )
          )
          found
        )
      )
    )
  )
)

;; 解析带符号整数，非法返回 nil
(defun tbp:parse-int (s / len i ok)
  (setq s (tbp:trim s)
        len (strlen s))
  (if (= len 0)
    nil
    (progn
      (setq i 1 ok T)
      (if (member (substr s 1 1) '("+" "-"))
        (if (= len 1)
          (setq ok nil)
          (setq i 2)
        )
      )
      (while (and ok (<= i len))
        (if (not (tbp:is-digit (substr s i 1)))
          (setq ok nil)
        )
        (setq i (1+ i))
      )
      (if ok (atoi s) nil)
    )
  )
)

;; 解析正实数（如字高、方框宽度），非法或 <=0 返回 nil
(defun tbp:parse-pos-real (s / len i ch dot-cnt ok v)
  (setq s (tbp:trim s)
        len (strlen s))
  (if (= len 0)
    nil
    (progn
      (setq i 1 dot-cnt 0 ok T)
      (if (= (substr s 1 1) "+")
        (if (= len 1)
          (setq ok nil)
          (setq i 2)
        )
      )
      (while (and ok (<= i len))
        (setq ch (substr s i 1))
        (cond
          ((tbp:is-digit ch) nil)
          ((= ch ".")
           (setq dot-cnt (1+ dot-cnt))
           (if (> dot-cnt 1) (setq ok nil))
          )
          (T (setq ok nil))
        )
        (setq i (1+ i))
      )
      (if ok
        (progn
          (setq v (atof s))
          (if (> v 0.0) v nil)
        )
        nil
      )
    )
  )
)

;; 实数格式化（最多保留 prec 位小数并去除多余末尾 0）
(defun tbp:fmt-num (v prec / s len)
  (if (or (null v) (not (numberp v)) (<= v 0.0))
    ""
    (progn
      (setq s (rtos (float v) 2 prec))
      (if (tbp:substr-pos "." s)
        (progn
          (while (and (> (setq len (strlen s)) 1) (= (substr s len 1) "0"))
            (setq s (substr s 1 (1- len)))
          )
          (if (and (> (setq len (strlen s)) 1) (= (substr s len 1) "."))
            (setq s (substr s 1 (1- len)))
          )
        )
      )
      s
    )
  )
)

;; 整数左侧补零至指定宽度
(defun tbp:pad-int (n width / neg s)
  (if (< n 0)
    (setq neg "-" s (itoa (- n)))
    (setq neg ""  s (itoa n))
  )
  (while (< (strlen s) width)
    (setq s (strcat "0" s))
  )
  (strcat neg s)
)

;; 获取当前系统年月字符串 (YYYY.MM)，采用小数位 6 避免下午 12 点后 rtos 进位
(defun tbp:today-ym (/ cdate ds)
  (setq cdate (getvar "CDATE"))
  (if (numberp cdate)
    (progn
      (setq ds (rtos cdate 2 6))
      (if (>= (strlen ds) 6)
        (strcat (substr ds 1 4) "." (substr ds 5 2))
        ""
      )
    )
    ""
  )
)

;; 清洗文件名中的非法字符（用于 PDF 导出命名）
(defun tbp:sanitize-filename (s / len i ch res bad)
  (if (not s)
    ""
    (progn
      (setq bad '("/" "\\" ":" "*" "?" "\"" "<" ">" "|" "\t" "\r" "\n")
            len (strlen s)
            i 1
            res "")
      (while (<= i len)
        (setq ch (substr s i 1))
        (if (member ch bad)
          (setq res (strcat res "_"))
          (setq res (strcat res ch))
        )
        (setq i (1+ i))
      )
      (tbp:trim res)
    )
  )
)

;; 解析图号末尾的连续数字段 -> (prefix start-int digit-width suffix) 或 nil
(defun tbp:parse-dwgno (s / len i end-idx start-idx num-len prefix num-str suffix)
  (if (not s)
    nil
    (progn
      (setq len (strlen s)
            i len
            end-idx nil
            start-idx nil)
      (while (and (> i 0) (null end-idx))
        (if (tbp:is-digit (substr s i 1))
          (setq end-idx i)
          (setq i (1- i))
        )
      )
      (if (null end-idx)
        nil
        (progn
          (setq start-idx end-idx
                i (1- end-idx))
          (while (and (> i 0) (tbp:is-digit (substr s i 1)))
            (setq start-idx i
                  i (1- i))
          )
          (setq num-len (1+ (- end-idx start-idx)))
          ;; 防止超过 8 位数字引起 32 位整数溢出
          (if (> num-len 8)
            (setq start-idx (- (1+ end-idx) 8)
                  num-len 8)
          )
          (setq prefix  (if (> start-idx 1) (substr s 1 (1- start-idx)) "")
                num-str (substr s start-idx num-len)
                suffix  (if (< end-idx len) (substr s (1+ end-idx)) ""))
          (list prefix (atoi num-str) (strlen num-str) suffix)
        )
      )
    )
  )
)

(defun tbp:format-dwgno (parsed idx step)
  (strcat
    (nth 0 parsed)
    (tbp:pad-int (+ (nth 1 parsed) (* idx step)) (nth 2 parsed))
    (nth 3 parsed)
  )
)

;; 单字符显示宽度（兼容 Unicode 模式与 UTF-8 字节模式）
(defun tbp:char-width (code)
  (cond
    ((< code 128) 1)
    ((> code 255) 2)
    ((>= code 192) 2)
    (T 0)
  )
)

;; 计算字符串在等宽字体下的大致显示宽度
(defun tbp:disp-width (s / i len w ch code)
  (if (not s)
    0
    (progn
      (setq len (strlen s) i 1 w 0)
      (while (<= i len)
        (setq ch (substr s i 1)
              code (ascii ch)
              w (+ w (tbp:char-width code))
              i (1+ i))
      )
      w
    )
  )
)

;; 右侧补空格对齐
(defun tbp:pad-right (s target-w / cur-w pad)
  (if (not s) (setq s ""))
  (setq cur-w (tbp:disp-width s)
        pad (- target-w cur-w))
  (while (> pad 0)
    (setq s (strcat s " ")
          pad (1- pad))
  )
  s
)

;; 按目标等宽列宽截断（超长加 ".."）或补空格对齐，避免破坏多字节字符与列分隔线
(defun tbp:fit-width (s target-w / cur-w limit i len w ch code cw res stopped)
  (if (not s) (setq s ""))
  (setq cur-w (tbp:disp-width s))
  (if (<= cur-w target-w)
    (tbp:pad-right s target-w)
    (progn
      (setq limit (max 0 (- target-w 2))
            len (strlen s)
            i 1
            w 0
            res ""
            stopped nil)
      (while (and (<= i len) (not stopped))
        (setq ch (substr s i 1)
              code (ascii ch)
              cw (tbp:char-width code))
        (cond
          ((= cw 0)
           (setq res (strcat res ch))
          )
          ((<= (+ w cw) limit)
           (setq res (strcat res ch)
                 w (+ w cw))
          )
          (T
           (setq stopped T)
          )
        )
        (setq i (1+ i))
      )
      (tbp:pad-right (strcat res "..") target-w)
    )
  )
)

;; 归并排序（纯 AutoLISP）
(defun tbp:merge (a b cmp / res)
  (setq res nil)
  (while (and a b)
    (if (apply cmp (list (car a) (car b)))
      (setq res (cons (car a) res) a (cdr a))
      (setq res (cons (car b) res) b (cdr b))
    )
  )
  (while a (setq res (cons (car a) res) a (cdr a)))
  (while b (setq res (cons (car b) res) b (cdr b)))
  (reverse res)
)

(defun tbp:merge-sort (lst cmp / n mid left right cur i)
  (setq n (length lst))
  (if (<= n 1)
    lst
    (progn
      (setq mid (/ n 2)
            left nil
            cur lst
            i 0)
      (while (< i mid)
        (setq left (cons (car cur) left)
              cur (cdr cur)
              i (1+ i))
      )
      (setq left (reverse left)
            right cur)
      (tbp:merge (tbp:merge-sort left cmp) (tbp:merge-sort right cmp) cmp)
    )
  )
)

;; 替换列表指定索引处的元素 (0-based)
(defun tbp:replace-nth (lst idx new-val / i res)
  (setq i 0 res nil)
  (foreach item lst
    (if (= i idx)
      (setq res (cons new-val res))
      (setq res (cons item res))
    )
    (setq i (1+ i))
  )
  (reverse res)
)

;; 交换列表中两个索引处的元素 (0-based)
(defun tbp:swap-nth (lst idx1 idx2 / v1 v2 i res)
  (setq v1 (nth idx1 lst)
        v2 (nth idx2 lst)
        i 0
        res nil)
  (foreach item lst
    (cond
      ((= i idx1) (setq res (cons v2 res)))
      ((= i idx2) (setq res (cons v1 res)))
      (T          (setq res (cons item res)))
    )
    (setq i (1+ i))
  )
  (reverse res)
)

;; 查找字符串在列表中的 0-based 索引，未找到返回 default-idx
(defun tbp:index-of-str (lst val default-idx / i found up)
  (setq i 0 found nil up (strcase (tbp:trim val)))
  (foreach item lst
    (if (and (null found) (= (strcase (tbp:trim item)) up))
      (setq found i)
    )
    (setq i (1+ i))
  )
  (if found found default-idx)
)


;;; ============================================================================
;;; 行数据结构辅助函数: row = (blk orig-alist cur-alist)
;;; ============================================================================

(defun tbp:alist-get (al key / pair)
  (if (and al (setq pair (assoc key al)) (cdr pair))
    (cdr pair)
    ""
  )
)

(defun tbp:alist-get-num (al key default-v / pair)
  (if (and al (setq pair (assoc key al)) (numberp (cdr pair)))
    (float (cdr pair))
    (float default-v)
  )
)

(defun tbp:alist-set (al key val / found res)
  (setq found nil res nil)
  (foreach pair al
    (if (= (car pair) key)
      (setq res (cons (cons key val) res)
            found T)
      (setq res (cons pair res))
    )
  )
  (if (not found)
    (setq res (cons (cons key val) res))
  )
  (reverse res)
)

(defun tbp:row-blk      (r)            (nth 0 r))
(defun tbp:row-orig     (r key)        (tbp:alist-get (nth 1 r) key))
(defun tbp:row-cur      (r key)        (tbp:alist-get (nth 2 r) key))
(defun tbp:row-orig-num (r key def)    (tbp:alist-get-num (nth 1 r) key def))
(defun tbp:row-cur-num  (r key def)    (tbp:alist-get-num (nth 2 r) key def))

(defun tbp:row-set-cur (r key val)
  (list (nth 0 r) (nth 1 r) (tbp:alist-set (nth 2 r) key val))
)

(defun tbp:row-set-both (r key val)
  (list (nth 0 r)
        (tbp:alist-set (nth 1 r) key val)
        (tbp:alist-set (nth 2 r) key val))
)

(defun tbp:row-reset (r)
  (list (nth 0 r) (nth 1 r) (nth 1 r))
)


;;; ============================================================================
;;; 文字实测宽度与超框自动缩字计算 (纯 AutoLISP textbox)
;;; ============================================================================

;; 实测属性文字实际渲染宽度（使用 AutoCAD 内置 textbox 依据真实字体计算）
(defun tbp:measure-text-width (text style height wfac oblique / use-sty wf tb)
  (if (or (null text) (= (tbp:trim text) "") (null height) (<= height 0.0))
    0.0
    (progn
      (setq use-sty (if (and style (/= style "") (tblsearch "STYLE" style))
                      style
                      (getvar "TEXTSTYLE"))
            wf (if (and (numberp wfac) (> wfac 0.0)) (float wfac) 1.0))
      (setq tb
        (textbox
          (list
            '(0 . "TEXT")
            (cons 1 text)
            (cons 7 use-sty)
            (cons 40 (float height))
            (cons 41 wf)
            '(50 . 0.0)
            (cons 51 (if (numberp oblique) (float oblique) 0.0))
          )
        )
      )
      (if (and tb (listp (car tb)) (listp (cadr tb)))
        (abs (- (car (cadr tb)) (car (car tb))))
        ;; 回退估算（极少数缺失字形时）
        (* (tbp:disp-width text) 0.55 (float height) wf)
      )
    )
  )
)

;; 策略 2：先压缩宽度因子（最低至 min-wfac=0.70），若仍超框再按比例调小字高（不低于 base-h * min-h-ratio）
;; 返回: (eff-h eff-wfac mode-str) 其中 mode-str 为 nil / "WFAC" / "BOTH"
(defun tbp:calc-autofit (text style base-h base-wfac oblique max-w min-wfac min-h-ratio
                         / target-w cur-w floor-wfac need-wfac w-after need-h min-h new-h)
  (setq base-h    (float base-h)
        base-wfac (if (and (numberp base-wfac) (> base-wfac 0.0)) (float base-wfac) 1.0))
  (if (or (null max-w) (<= max-w 0.0) (<= base-h 0.0) (null text) (= (tbp:trim text) ""))
    (list base-h base-wfac nil)
    (progn
      ;; 预留 4% 边距避免文字紧贴表格边线
      (setq target-w (* (float max-w) 0.96)
            cur-w    (tbp:measure-text-width text style base-h base-wfac oblique))
      (if (<= cur-w target-w)
        (list base-h base-wfac nil)
        (progn
          (setq floor-wfac (min base-wfac (float min-wfac))
                need-wfac  (* base-wfac (/ target-w cur-w)))
          (if (>= need-wfac floor-wfac)
            (progn
              ;; 仅压缩宽度因子即可容纳（向下取 2 位小数确保不超框）
              (setq need-wfac (/ (float (fix (* need-wfac 100.0))) 100.0))
              (if (< need-wfac floor-wfac) (setq need-wfac floor-wfac))
              (list base-h need-wfac "WFAC")
            )
            (progn
              ;; 宽度因子压至下限后，实测再按比例调小字高
              (setq w-after (tbp:measure-text-width text style base-h floor-wfac oblique))
              (if (> w-after target-w)
                (progn
                  (setq min-h  (max 0.01 (* base-h (float min-h-ratio)))
                        need-h (* base-h (/ target-w w-after))
                        new-h  (max min-h need-h)
                        new-h  (/ (float (fix (* new-h 100.0))) 100.0))
                  (if (< new-h min-h) (setq new-h min-h))
                  (list new-h floor-wfac "BOTH")
                )
                (list base-h floor-wfac "WFAC")
              )
            )
          )
        )
      )
    )
  )
)


;;; ============================================================================
;;; 图框属性读写、精确外框计算（支持嵌套块/旋转）与空间排序函数
;;; ============================================================================

(defun tbp:has-attribs-p (ent / ed)
  (and ent
       (setq ed (entget ent))
       (= "INSERT" (cdr (assoc 0 ed)))
       (= 1 (cdr (assoc 66 ed)))
  )
)

(defun tbp:get-block-sx (blk-ent / ed sx)
  (setq ed (entget blk-ent)
        sx (if (assoc 41 ed) (abs (float (cdr (assoc 41 ed)))) 1.0))
  (if (<= sx 1e-6) 1.0 sx)
)

;; 获取块内全部 ATTRIB: ((att-ent tag val height wfac style oblique) ...)
(defun tbp:get-attribs (blk-ent / nxt ed etype val h wf sty obl res)
  (setq res nil)
  (if (tbp:has-attribs-p blk-ent)
    (progn
      (setq nxt (entnext blk-ent))
      (while (and nxt
                  (setq ed (entget nxt))
                  (/= "SEQEND" (setq etype (cdr (assoc 0 ed)))))
        (if (= "ATTRIB" etype)
          (progn
            (setq val (cdr (assoc 1 ed))
                  h   (if (assoc 40 ed) (float (cdr (assoc 40 ed))) 0.0)
                  wf  (if (assoc 41 ed) (float (cdr (assoc 41 ed))) 1.0)
                  sty (if (assoc 7 ed)  (cdr (assoc 7 ed)) (getvar "TEXTSTYLE"))
                  obl (if (assoc 51 ed) (float (cdr (assoc 51 ed))) 0.0))
            (if (<= wf 0.0) (setq wf 1.0))
            (setq res (cons (list nxt
                                  (cdr (assoc 2 ed))
                                  (if val val "")
                                  h wf sty obl)
                            res))
          )
        )
        (setq nxt (entnext nxt))
      )
    )
  )
  (reverse res)
)

;; 汇总所有选中图框中出现过的属性标记（保留首个图框顺序，不区分大小写去重）
(defun tbp:collect-all-tags (blk-list / tags seen-up atts tag tag-up)
  (setq tags nil seen-up nil)
  (foreach blk blk-list
    (setq atts (tbp:get-attribs blk))
    (foreach item atts
      (setq tag (nth 1 item))
      (if (and tag (/= tag ""))
        (progn
          (setq tag-up (strcase tag))
          (if (not (member tag-up seen-up))
            (setq tags (cons tag tags)
                  seen-up (cons tag-up seen-up))
          )
        )
      )
    )
  )
  (reverse tags)
)

;; 获取指定标记的完整属性信息: (val height wfac style oblique)
(defun tbp:get-attrib-info (blk-ent tag / atts target found)
  (if (or (null tag) (= tag ""))
    (list "" 0.0 1.0 (getvar "TEXTSTYLE") 0.0)
    (progn
      (setq atts (tbp:get-attribs blk-ent)
            target (strcase tag)
            found nil)
      (while (and atts (not found))
        (if (= (strcase (nth 1 (car atts))) target)
          (setq found (list (nth 2 (car atts))
                            (nth 3 (car atts))
                            (nth 4 (car atts))
                            (nth 5 (car atts))
                            (nth 6 (car atts))))
        )
        (setq atts (cdr atts))
      )
      (if found found (list "" 0.0 1.0 (getvar "TEXTSTYLE") 0.0))
    )
  )
)

(defun tbp:get-attrib-val (blk-ent tag)
  (nth 0 (tbp:get-attrib-info blk-ent tag))
)

;; 修改块内指定标记的属性值及可选字高(new-h)、宽度因子(new-wfac)，不调用 entupd
;; 返回: 'OK / 'LOCKED / 'MISSING
(defun tbp:set-attrib-raw (blk-ent tag new-val new-h new-wfac
                           / atts target matched updated att-ent ed new-ed has41)
  (if (or (null tag) (= tag ""))
    'MISSING
    (progn
      (setq atts (tbp:get-attribs blk-ent)
            target (strcase tag)
            matched nil
            updated nil)
      (foreach item atts
        (if (= (strcase (nth 1 item)) target)
          (progn
            (setq matched T
                  att-ent (nth 0 item)
                  ed (entget att-ent)
                  has41 (not (null (assoc 41 ed)))
                  new-ed (mapcar
                           '(lambda (pair)
                              (cond
                                ((and new-val (= (car pair) 1))
                                 (cons 1 new-val))
                                ((and new-h (> new-h 0.0) (= (car pair) 40))
                                 (cons 40 (float new-h)))
                                ((and new-wfac (> new-wfac 0.0) (= (car pair) 41))
                                 (cons 41 (float new-wfac)))
                                (T pair)
                              )
                            )
                           ed
                         ))
            (if (and new-wfac (> new-wfac 0.0) (not has41))
              (setq new-ed (append new-ed (list (cons 41 (float new-wfac)))))
            )
            (if (entmod new-ed)
              (setq updated T)
            )
          )
        )
      )
      (cond
        (updated 'OK)
        (matched 'LOCKED)
        (T       'MISSING)
      )
    )
  )
)

;; 2D 点变换（先减块基点，再缩放、旋转、平移）
(defun tbp:xform-pt2d (pt base sx sy rot ins / lx ly px py c s rx ry)
  (setq lx (- (car pt) (car base))
        ly (- (cadr pt) (cadr base))
        px (* lx sx)
        py (* ly sy)
        c  (cos rot)
        s  (sin rot)
        rx (- (* px c) (* py s))
        ry (+ (* px s) (* py c)))
  (list (+ rx (car ins)) (+ ry (cadr ins)))
)

;; 合并点到 bbox: (minx maxx miny maxy)
(defun tbp:bbox-add-pt (bb x y)
  (if (null bb)
    (list x x y y)
    (list (min (nth 0 bb) x)
          (max (nth 1 bb) x)
          (min (nth 2 bb) y)
          (max (nth 3 bb) y))
  )
)

;; 递归计算块定义的局部外框 (minx maxx miny maxy)
;; include-text-p = nil 时忽略 TEXT/MTEXT/ATTDEF，防止文字超出图框导致打印窗口偏移
(defun tbp:block-def-local-bbox (bname depth include-text-p
                                 / tbl e eed etype bb sub-bb p r ins sx sy rot c4
                                   vtx ved vtype)
  (if (or (null bname) (> depth 6) (null (setq tbl (tblsearch "BLOCK" bname))))
    nil
    (progn
      (setq e (cdr (assoc -2 tbl))
            bb nil)
      (while e
        (setq eed (entget e)
              etype (cdr (assoc 0 eed)))
        (cond
          ((= etype "LINE")
           (if (setq p (cdr (assoc 10 eed))) (setq bb (tbp:bbox-add-pt bb (car p) (cadr p))))
           (if (setq p (cdr (assoc 11 eed))) (setq bb (tbp:bbox-add-pt bb (car p) (cadr p))))
          )
          ((= etype "LWPOLYLINE")
           (foreach pair eed
             (if (= (car pair) 10)
               (setq bb (tbp:bbox-add-pt bb (car (cdr pair)) (cadr (cdr pair))))
             )
           )
          )
          ((= etype "POLYLINE")
           (setq vtx (entnext e))
           (while (and vtx
                       (setq ved (entget vtx))
                       (/= "SEQEND" (setq vtype (cdr (assoc 0 ved)))))
             (if (and (= vtype "VERTEX") (setq p (cdr (assoc 10 ved))))
               (setq bb (tbp:bbox-add-pt bb (car p) (cadr p)))
             )
             (setq vtx (entnext vtx))
           )
          )
          ((or (= etype "CIRCLE") (= etype "ARC"))
           (setq p (cdr (assoc 10 eed))
                 r (cdr (assoc 40 eed)))
           (if (and p (numberp r))
             (progn
               (setq bb (tbp:bbox-add-pt bb (- (car p) r) (- (cadr p) r)))
               (setq bb (tbp:bbox-add-pt bb (+ (car p) r) (+ (cadr p) r)))
             )
           )
          )
          ((or (= etype "SOLID") (= etype "TRACE") (= etype "3DFACE"))
           (foreach code '(10 11 12 13)
             (if (setq p (cdr (assoc code eed)))
               (setq bb (tbp:bbox-add-pt bb (car p) (cadr p)))
             )
           )
          )
          ((= etype "INSERT")
           (setq sub-bb (tbp:block-def-local-bbox (cdr (assoc 2 eed)) (1+ depth) include-text-p))
           (if sub-bb
             (progn
               (setq ins (cdr (assoc 10 eed))
                     sx  (if (assoc 41 eed) (cdr (assoc 41 eed)) 1.0)
                     sy  (if (assoc 42 eed) (cdr (assoc 42 eed)) 1.0)
                     rot (if (assoc 50 eed) (cdr (assoc 50 eed)) 0.0)
                     c4  (list (list (nth 0 sub-bb) (nth 2 sub-bb))
                               (list (nth 1 sub-bb) (nth 2 sub-bb))
                               (list (nth 1 sub-bb) (nth 3 sub-bb))
                               (list (nth 0 sub-bb) (nth 3 sub-bb))))
               (foreach pt c4
                 (setq p (tbp:xform-pt2d pt
                           (if (assoc 10 (tblsearch "BLOCK" (cdr (assoc 2 eed))))
                             (cdr (assoc 10 (tblsearch "BLOCK" (cdr (assoc 2 eed)))))
                             '(0.0 0.0 0.0))
                           sx sy rot ins))
                 (setq bb (tbp:bbox-add-pt bb (car p) (cadr p)))
               )
             )
           )
          )
          ((and include-text-p (member etype '("TEXT" "MTEXT" "ATTDEF")))
           (if (setq p (cdr (assoc 10 eed))) (setq bb (tbp:bbox-add-pt bb (car p) (cadr p))))
           (if (setq p (cdr (assoc 11 eed))) (setq bb (tbp:bbox-add-pt bb (car p) (cadr p))))
          )
        )
        (setq e (entnext e))
      )
      bb
    )
  )
)

;; 计算图框 INSERT 在当前 UCS 下的精确外框: (list umin-pt umax-pt) 或 nil
(defun tbp:get-block-bbox-ucs (blk-ent / ed bname tbl base ins sx sy rot norm lbb c4 ubb pt ocs wcs ucs)
  (setq ed    (entget blk-ent)
        bname (cdr (assoc 2 ed))
        ins   (cdr (assoc 10 ed))
        sx    (if (assoc 41 ed) (cdr (assoc 41 ed)) 1.0)
        sy    (if (assoc 42 ed) (cdr (assoc 42 ed)) 1.0)
        rot   (if (assoc 50 ed) (cdr (assoc 50 ed)) 0.0)
        norm  (if (assoc 210 ed) (cdr (assoc 210 ed)) '(0.0 0.0 1.0))
        tbl   (if bname (tblsearch "BLOCK" bname) nil)
        base  (if (and tbl (assoc 10 tbl)) (cdr (assoc 10 tbl)) '(0.0 0.0 0.0))
        lbb   (tbp:block-def-local-bbox bname 0 nil))
  (if (null lbb)
    (setq lbb (tbp:block-def-local-bbox bname 0 T))
  )
  (if (null lbb)
    nil
    (progn
      (setq c4  (list (list (nth 0 lbb) (nth 2 lbb))
                      (list (nth 1 lbb) (nth 2 lbb))
                      (list (nth 1 lbb) (nth 3 lbb))
                      (list (nth 0 lbb) (nth 3 lbb)))
            ubb nil)
      (foreach pt c4
        (setq ocs (tbp:xform-pt2d pt base sx sy rot ins)
              wcs (trans (list (car ocs) (cadr ocs) (if (caddr ins) (caddr ins) 0.0)) norm 0)
              ucs (trans wcs 0 1)
              ubb (tbp:bbox-add-pt ubb (car ucs) (cadr ucs)))
      )
      (list (list (nth 0 ubb) (nth 2 ubb) 0.0)
            (list (nth 1 ubb) (nth 3 ubb) 0.0))
    )
  )
)

;; 估算单个图框尺寸以获得比例自适应的行列归类容差
(defun tbp:estimate-single-block-tol (blk-ent / bb w h)
  (setq bb (tbp:get-block-bbox-ucs blk-ent))
  (if bb
    (progn
      (setq w (abs (- (car (cadr bb)) (car (car bb))))
            h (abs (- (cadr (cadr bb)) (cadr (car bb)))))
      (cond
        ((and (> w 0.0) (> h 0.0)) (* 0.25 (min w h)))
        ((> w 0.0) (* 0.25 w))
        ((> h 0.0) (* 0.25 h))
        (T 0.0)
      )
    )
    0.0
  )
)

;; 遍历所选图框列表，取首个有效的非零行列容差
(defun tbp:estimate-block-tol (blk-list / tol cur)
  (setq tol 0.0 cur blk-list)
  (while (and cur (<= tol 0.0))
    (setq tol (tbp:estimate-single-block-tol (car cur))
          cur (cdr cur))
  )
  tol
)

(defun tbp:sort-blocks (blk-list mode / tol items sorted groups cur-group anchor-coord res)
  (if (<= (length blk-list) 1)
    blk-list
    (progn
      (setq tol (tbp:estimate-block-tol blk-list))
      (setq items
        (mapcar
          '(lambda (e / pt)
             (setq pt (cdr (assoc 10 (entget e))))
             (list e (car pt) (cadr pt))
           )
          blk-list
        )
      )
      (if (= mode "R")
        (progn
          (setq sorted (tbp:merge-sort items '(lambda (a b) (> (nth 2 a) (nth 2 b))))
                groups nil
                cur-group (list (car sorted))
                anchor-coord (nth 2 (car sorted)))
          (foreach it (cdr sorted)
            (if (<= (abs (- (nth 2 it) anchor-coord)) tol)
              (setq cur-group (cons it cur-group))
              (progn
                (setq groups (cons (tbp:merge-sort cur-group '(lambda (a b) (< (nth 1 a) (nth 1 b)))) groups)
                      cur-group (list it)
                      anchor-coord (nth 2 it))
              )
            )
          )
          (setq groups (cons (tbp:merge-sort cur-group '(lambda (a b) (< (nth 1 a) (nth 1 b)))) groups))
        )
        (progn
          (setq sorted (tbp:merge-sort items '(lambda (a b) (< (nth 1 a) (nth 1 b))))
                groups nil
                cur-group (list (car sorted))
                anchor-coord (nth 1 (car sorted)))
          (foreach it (cdr sorted)
            (if (<= (abs (- (nth 1 it) anchor-coord)) tol)
              (setq cur-group (cons it cur-group))
              (progn
                (setq groups (cons (tbp:merge-sort cur-group '(lambda (a b) (> (nth 2 a) (nth 2 b)))) groups)
                      cur-group (list it)
                      anchor-coord (nth 1 it))
              )
            )
          )
          (setq groups (cons (tbp:merge-sort cur-group '(lambda (a b) (> (nth 2 a) (nth 2 b)))) groups))
        )
      )
      (setq res nil)
      (foreach grp (reverse groups)
        (foreach it grp
          (setq res (cons (nth 0 it) res))
        )
      )
      (reverse res)
    )
  )
)

(defun tbp:select-by-pick (/ blk-list done sel ent)
  (setq blk-list nil done nil *tbp-hl-list* nil)
  (princ "\n请按顺序逐个点选图框块 (回车/右键结束选择):")
  (while (not done)
    (setq sel (entsel (strcat "\n点选第 " (itoa (1+ (length blk-list))) " 个图框块 (回车结束): ")))
    (cond
      ((null sel) (setq done T))
      (T
       (setq ent (car sel))
       (cond
         ((not (tbp:has-attribs-p ent))
          (princ "\n  [提示] 所选对象不是带属性的图框块，已忽略。")
         )
         ((member ent blk-list)
          (princ "\n  [提示] 该图框块已选过，已忽略。")
         )
         (T
          (setq blk-list (cons ent blk-list)
                *tbp-hl-list* blk-list)
          (redraw ent 3)
          (princ (strcat " -> 已选第 " (itoa (length blk-list)) " 个。"))
         )
       )
      )
    )
  )
  (foreach e blk-list (redraw e 4))
  (setq *tbp-hl-list* nil)
  (reverse blk-list)
)

(defun tbp:select-by-box (/ ss i n blk-list sort-mode)
  (princ "\n请框选需要批量获取的图框块 (自动过滤带属性的块): ")
  (setq ss (ssget '((0 . "INSERT") (66 . 1))))
  (if (not ss)
    nil
    (progn
      (setq n (sslength ss)
            i 0
            blk-list nil)
      (while (< i n)
        (setq blk-list (cons (ssname ss i) blk-list)
              i (1+ i))
      )
      (setq blk-list (reverse blk-list))
      (princ (strcat "\n共获取到 " (itoa n) " 个图框块。"))
      (if (> n 1)
        (progn
          (initget "R C")
          (setq sort-mode (getkword "\n初始排序方式 [先行后列-左上到右下(R)/先列后行-左上到右下(C)] <R>: "))
          (if (null sort-mode) (setq sort-mode "R"))
          (tbp:sort-blocks blk-list sort-mode)
        )
        blk-list
      )
    )
  )
)

(defun tbp:select-blocks (/ sel-mode)
  (initget "B P")
  (setq sel-mode (getkword "\n获取图框方式 [框选排序(B)/逐个点选(P)] <B>: "))
  (if (null sel-mode) (setq sel-mode "B"))
  (if (= sel-mode "P")
    (tbp:select-by-pick)
    (tbp:select-by-box)
  )
)

;; 查找默认属性标记在 popup 列表中的索引 (0 表示 "(不修改)", 1..N 对应 tags)
(defun tbp:find-tag-popup-idx (tags candidates exclude-idxs / found cand-up i)
  (setq found 0)
  (while (and candidates (= found 0))
    (setq cand-up (strcase (car candidates))
          i 1)
    (foreach tag tags
      (if (and (= found 0)
               (not (member i exclude-idxs))
               (= (strcase tag) cand-up))
        (setq found i)
      )
      (setq i (1+ i))
    )
    (setq candidates (cdr candidates))
  )
  found
)


;;; ============================================================================
;;; 批量打印辅助函数（纯 AutoLISP -PLOT，支持按图纸规格自动匹配纸张）
;;; ============================================================================

;; 去除路径末尾多余斜杠
(defun tbp:strip-trailing-slash (dir / len last-ch)
  (setq dir (tbp:trim dir))
  (while (and (> (setq len (strlen dir)) 1)
              (member (setq last-ch (substr dir len 1)) '("/" "\\")))
    (setq dir (substr dir 1 (1- len)))
  )
  dir
)

;; 展开 macOS 路径开头的 "~" 或 "~/" 为当前用户主目录
(defun tbp:expand-home-path (dir / home)
  (setq dir (tbp:trim dir))
  (if (and (>= (strlen dir) 1) (= (substr dir 1 1) "~"))
    (progn
      (setq home (getenv "HOME"))
      (if (and home (/= home ""))
        (cond
          ((= dir "~") (tbp:strip-trailing-slash home))
          ((member (substr dir 2 1) '("/" "\\"))
           (strcat (tbp:strip-trailing-slash home) (substr dir 2)))
          (T dir)
        )
        dir
      )
    )
    dir
  )
)

;; 获取默认 PDF 输出目录（当前图纸目录/PDF_Output）
(defun tbp:default-pdf-dir (/ pfx)
  (setq pfx (getvar "DWGPREFIX"))
  (if (or (null pfx) (= pfx ""))
    (setq pfx (getvar "TEMPPREFIX"))
  )
  (if (or (null pfx) (= pfx ""))
    "/tmp/PDF_Output"
    (strcat (tbp:strip-trailing-slash pfx) "/PDF_Output")
  )
)

;; 确保多级目录存在（支持 ~/ 展开与逐级创建嵌套路径）
(defun tbp:ensure-dir (dir / len i ch cur)
  (setq dir (tbp:strip-trailing-slash (tbp:expand-home-path dir)))
  (cond
    ((= dir "") nil)
    ((and vl-file-directory-p (vl-file-directory-p dir)) T)
    (vl-mkdir
     (setq len (strlen dir)
           i 2)
     (while (<= i len)
       (setq ch (substr dir i 1))
       (if (or (= ch "/") (= ch "\\"))
         (progn
           (setq cur (substr dir 1 (1- i)))
           (if (and (/= cur "") (not (and vl-file-directory-p (vl-file-directory-p cur))))
             (vl-mkdir cur)
           )
         )
       )
       (setq i (1+ i))
     )
     (if (not (and vl-file-directory-p (vl-file-directory-p dir)))
       (vl-mkdir dir)
     )
     (if vl-file-directory-p (vl-file-directory-p dir) T)
    )
    (T T)
  )
)

;; 从图纸规格字符串识别标准图幅代码 ("A0".."A4")，未识别返回 nil
(defun tbp:size-code-from-str (size-str / up)
  (setq up (strcase (tbp:trim size-str)))
  (cond
    ((tbp:substr-pos "A0" up) "A0")
    ((tbp:substr-pos "A1" up) "A1")
    ((tbp:substr-pos "A2" up) "A2")
    ((tbp:substr-pos "A3" up) "A3")
    ((tbp:substr-pos "A4" up) "A4")
    (T nil)
  )
)

;; 根据图纸规格属性（如 A1 / A3 / A1+1/4）自动匹配 ISO 纸张名称
;; 若默认纸张采用 "ISO full bleed" 风格则匹配满幅纸张，否则匹配标准 ISO 纸张
(defun tbp:match-paper-by-size (size-str default-paper / code fb)
  (setq code (tbp:size-code-from-str size-str)
        fb   (not (null (tbp:substr-pos "FULL BLEED" (strcase default-paper)))))
  (cond
    ((= code "A0")
     (if fb "ISO full bleed A0 (841.00 x 1189.00 MM)" "ISO A0 (841.00 x 1189.00 MM)"))
    ((= code "A1")
     (if fb "ISO full bleed A1 (841.00 x 594.00 MM)"  "ISO A1 (841.00 x 594.00 MM)"))
    ((= code "A2")
     (if fb "ISO full bleed A2 (594.00 x 420.00 MM)"  "ISO A2 (594.00 x 420.00 MM)"))
    ((= code "A3")
     (if fb "ISO full bleed A3 (420.00 x 297.00 MM)"  "ISO A3 (420.00 x 297.00 MM)"))
    ((= code "A4")
     (if fb "ISO full bleed A4 (297.00 x 210.00 MM)"  "ISO A4 (297.00 x 210.00 MM)"))
    (T default-paper)
  )
)

;; 获取宽高互换的 ISO 纸张备用名（兼容部分 macOS PC3 媒体名宽高顺序不同的情况）
(defun tbp:alt-paper-by-size (size-str default-paper / code fb)
  (setq code (tbp:size-code-from-str size-str)
        fb   (not (null (tbp:substr-pos "FULL BLEED" (strcase default-paper)))))
  (cond
    ((= code "A0")
     (if fb "ISO full bleed A0 (1189.00 x 841.00 MM)" "ISO A0 (1189.00 x 841.00 MM)"))
    ((= code "A1")
     (if fb "ISO full bleed A1 (594.00 x 841.00 MM)"  "ISO A1 (594.00 x 841.00 MM)"))
    ((= code "A2")
     (if fb "ISO full bleed A2 (420.00 x 594.00 MM)"  "ISO A2 (420.00 x 594.00 MM)"))
    ((= code "A3")
     (if fb "ISO full bleed A3 (297.00 x 420.00 MM)"  "ISO A3 (297.00 x 420.00 MM)"))
    ((= code "A4")
     (if fb "ISO full bleed A4 (210.00 x 297.00 MM)"  "ISO A4 (210.00 x 297.00 MM)"))
    (T nil)
  )
)

;; 构造 PDF 文件完整路径：
;;   1) 同批次内（used-paths-up）绝不自相覆盖，自动追加 _2/_3；
;;   2) 若磁盘上已有本次打印前的旧文件：overwrite-p=T 时先删除覆盖，否则追加序号避免 -PLOT 弹窗卡死。
(defun tbp:resolve-pdf-path (out-dir base-name overwrite-p used-paths-up / dir k cand cand-up ok)
  (setq dir  (tbp:strip-trailing-slash (tbp:expand-home-path out-dir))
        base-name (tbp:sanitize-filename base-name))
  (if (= base-name "") (setq base-name "Sheet"))
  (setq k 1 ok nil cand "")
  (while (not ok)
    (setq cand (if (= k 1)
                 (strcat dir "/" base-name ".pdf")
                 (strcat dir "/" base-name "_" (itoa k) ".pdf"))
          cand-up (strcase cand))
    (cond
      ((member cand-up used-paths-up)
       (setq k (1+ k))
      )
      ((findfile cand)
       (if (and overwrite-p vl-file-delete)
         (vl-file-delete cand)
       )
       (if (findfile cand)
         (setq k (1+ k))
         (setq ok T)
       )
      )
      (T
       (setq ok T)
      )
    )
  )
  cand
)

;; 根据命名规则生成 PDF 文件基础名
(defun tbp:make-pdf-basename (rule idx no-val name-val / idx-s n1 n2 raw)
  (setq idx-s (tbp:pad-int (1+ idx) 2)
        n1    (tbp:sanitize-filename no-val)
        n2    (tbp:sanitize-filename name-val))
  (setq raw
    (cond
      ((= rule 0)
       (cond
         ((and (/= n1 "") (/= n2 "")) (strcat idx-s "_" n1 "_" n2))
         ((/= n1 "")                  (strcat idx-s "_" n1))
         ((/= n2 "")                  (strcat idx-s "_" n2))
         (T                           (strcat "Sheet_" idx-s))
       )
      )
      ((= rule 1)
       (cond
         ((and (/= n1 "") (/= n2 "")) (strcat n1 "_" n2))
         ((/= n1 "")                  n1)
         ((/= n2 "")                  n2)
         (T                           (strcat "Sheet_" idx-s))
       )
      )
      ((= rule 2) (if (/= n1 "") n1 (strcat "Sheet_" idx-s)))
      ((= rule 3) (if (/= n2 "") n2 (strcat "Sheet_" idx-s)))
      (T          (strcat "Sheet_" idx-s))
    )
  )
  (tbp:sanitize-filename raw)
)

;; 原子同步执行一次完整的 _.-PLOT 命令（优先使用 command-s，防止 macOS 多段 command 异步冲突）
(defun tbp:exec-plot-sync (layout dev paper orient umin umax scale-str
                           use-ctb-p ctb-str lw-s is-model is-pdf pdf-path)
  (if command-s
    (cond
      ((and use-ctb-p is-model is-pdf)
       (command-s "_.-PLOT" "Y" layout dev paper "M" orient "N" "W" "_non" umin "_non" umax scale-str "C" "Y" ctb-str lw-s "A" pdf-path "N" "Y"))
      ((and use-ctb-p is-model (not is-pdf))
       (command-s "_.-PLOT" "Y" layout dev paper "M" orient "N" "W" "_non" umin "_non" umax scale-str "C" "Y" ctb-str lw-s "A" "N" "N" "Y"))
      ((and (not use-ctb-p) is-model is-pdf)
       (command-s "_.-PLOT" "Y" layout dev paper "M" orient "N" "W" "_non" umin "_non" umax scale-str "C" "N" lw-s "A" pdf-path "N" "Y"))
      ((and (not use-ctb-p) is-model (not is-pdf))
       (command-s "_.-PLOT" "Y" layout dev paper "M" orient "N" "W" "_non" umin "_non" umax scale-str "C" "N" lw-s "A" "N" "N" "Y"))
      ((and use-ctb-p (not is-model) is-pdf)
       (command-s "_.-PLOT" "Y" layout dev paper "M" orient "N" "W" "_non" umin "_non" umax scale-str "C" "Y" ctb-str lw-s "N" "N" "N" pdf-path "N" "Y"))
      ((and use-ctb-p (not is-model) (not is-pdf))
       (command-s "_.-PLOT" "Y" layout dev paper "M" orient "N" "W" "_non" umin "_non" umax scale-str "C" "Y" ctb-str lw-s "N" "N" "N" "N" "N" "Y"))
      ((and (not use-ctb-p) (not is-model) is-pdf)
       (command-s "_.-PLOT" "Y" layout dev paper "M" orient "N" "W" "_non" umin "_non" umax scale-str "C" "N" lw-s "N" "N" "N" pdf-path "N" "Y"))
      (T
       (command-s "_.-PLOT" "Y" layout dev paper "M" orient "N" "W" "_non" umin "_non" umax scale-str "C" "N" lw-s "N" "N" "N" "N" "N" "Y"))
    )
    (progn
      (command "_.-PLOT" "Y" layout dev paper "M" orient "N" "W" "_non" umin "_non" umax scale-str "C")
      (if use-ctb-p (command "Y" ctb-str lw-s) (command "N" lw-s))
      (if is-model (command "A") (command "N" "N" "N"))
      (if is-pdf (command pdf-path "N" "Y") (command "N" "N" "Y"))
    )
  )
)

;; 安全尝试一次指定纸张的打印，返回 (list ok-flag err-msg)
(defun tbp:try-plot-with-paper (layout dev paper orient umin umax scale-str
                                use-ctb-p ctb-str lw-s is-model is-pdf pdf-path
                                / call-res err-msg wait-i)
  (if vl-catch-all-apply
    (setq call-res
      (vl-catch-all-apply 'tbp:exec-plot-sync
        (list layout dev paper orient umin umax scale-str
              use-ctb-p ctb-str lw-s is-model is-pdf pdf-path)))
    (progn
      (tbp:exec-plot-sync layout dev paper orient umin umax scale-str
                          use-ctb-p ctb-str lw-s is-model is-pdf pdf-path)
      (setq call-res T)
    )
  )
  ;; 清理任何未结束的残留命令提示
  (if (> (getvar "CMDACTIVE") 0)
    (progn
      (while (> (getvar "CMDACTIVE") 0) (command))
      (list nil "命令参数未匹配（请检查设备名/纸张名/样式表是否有效）")
    )
    (if (and vl-catch-all-error-p (vl-catch-all-error-p call-res))
      (progn
        (setq err-msg (if vl-catch-all-error-message
                        (vl-catch-all-error-message call-res)
                        "打印命令执行异常"))
        (list nil err-msg)
      )
      (if is-pdf
        (progn
          ;; 等待 macOS PDF 写入落盘（最多重试 4 次，每次 250ms）
          (setq wait-i 0)
          (while (and (< wait-i 4) (null (findfile pdf-path)))
            (if command-s
              (command-s "_.DELAY" 250)
              (command "_.DELAY" 250)
            )
            (setq wait-i (1+ wait-i))
          )
          (if (findfile pdf-path)
            (list T pdf-path)
            (list nil "未生成目标 PDF（请检查纸张名称或输出目录权限）")
          )
        )
        (list T (strcat "已发送至 " dev))
      )
    )
  )
)

;; 执行单个图框块的 -PLOT 打印（含自动宽高互换纸张别名重试）
;; 返回: (list ok-flag paper-used detail-str)
(defun tbp:plot-single-block (blk size-val plt-mode dev default-paper auto-paper-p
                              orient-mode scale-str ctb-str use-lw-p pdf-path
                              / bb umin umax bw bh orient paper alt-paper layout
                                is-model is-pdf use-ctb-p lw-s r1 r2)
  (setq bb (tbp:get-block-bbox-ucs blk))
  (if (null bb)
    (list nil default-paper "无法计算图框外框坐标")
    (progn
      (setq umin (car bb)
            umax (cadr bb)
            bw   (abs (- (car umax) (car umin)))
            bh   (abs (- (cadr umax) (cadr umin))))
      (if (or (<= bw 1e-6) (<= bh 1e-6))
        (list nil default-paper "图框外框尺寸为零")
        (progn
          (setq orient
            (cond
              ((= orient-mode 1) "L")
              ((= orient-mode 2) "P")
              (T (if (>= bw bh) "L" "P"))
            )
          )
          (setq paper     (if auto-paper-p
                            (tbp:match-paper-by-size size-val default-paper)
                            default-paper)
                alt-paper (if auto-paper-p
                            (tbp:alt-paper-by-size size-val default-paper)
                            nil)
                is-model  (= (getvar "TILEMODE") 1)
                is-pdf    (= plt-mode 0)
                layout    (if is-model "Model" (getvar "CTAB"))
                ctb-str   (tbp:trim ctb-str)
                use-ctb-p (not (or (= ctb-str "") (= ctb-str ".") (= ctb-str "无(.)")
                                   (= (strcase ctb-str) "NONE")))
                lw-s      (if use-lw-p "Y" "N")
                scale-str (if (= (tbp:trim scale-str) "") "F" (tbp:trim scale-str)))

          (setq r1 (tbp:try-plot-with-paper
                     layout dev paper orient umin umax scale-str
                     use-ctb-p ctb-str lw-s is-model is-pdf pdf-path))
          (if (nth 0 r1)
            (list T paper (nth 1 r1))
            ;; 若首次按规格匹配的纸张名失败，自动尝试宽高互换的 ISO 纸张别名重试一次
            (if (and alt-paper (/= alt-paper paper))
              (progn
                (princ (strcat "\n    [重试] 尝试备用纸张名: " alt-paper))
                (setq r2 (tbp:try-plot-with-paper
                           layout dev alt-paper orient umin umax scale-str
                           use-ctb-p ctb-str lw-s is-model is-pdf pdf-path))
                (if (nth 0 r2)
                  (list T alt-paper (nth 1 r2))
                  (list nil paper (nth 1 r1))
                )
              )
              (list nil paper (nth 1 r1))
            )
          )
        )
      )
    )
  )
)


;;; ============================================================================
;;; 打印配置持久化保存与读取（支持跨重启保存/载入）
;;; ============================================================================

(defun tbp:fallback-plot-cfg-path (/ tmp)
  (setq tmp (getvar "TEMPPREFIX"))
  (if (or (null tmp) (= tmp ""))
    "/tmp/BatchTitleBlockPanel_plot.cfg"
    (strcat (tbp:strip-trailing-slash tmp) "/BatchTitleBlockPanel_plot.cfg")
  )
)

;; 将打印设置 alist 保存到本地 .cfg 文件（采用 AutoLISP 原生 prin1 格式，兼容中文路径与特殊字符）
(defun tbp:save-plot-cfg (cfg-alist / path fp pair)
  (setq path (if (and *TBP-PLOT-CFG-PATH* (/= *TBP-PLOT-CFG-PATH* ""))
               *TBP-PLOT-CFG-PATH*
               (tbp:fallback-plot-cfg-path))
        fp   (open path "w"))
  (if (null fp)
    (progn
      (setq path (tbp:fallback-plot-cfg-path)
            fp   (open path "w"))
    )
  )
  (if (null fp)
    nil
    (progn
      (write-line "(setq *TBP-LOADED-PLOT-CFG* '(" fp)
      (foreach pair cfg-alist
        (princ "  " fp)
        (prin1 pair fp)
        (write-line "" fp)
      )
      (write-line "))" fp)
      (close fp)
      path
    )
  )
)

;; 从本地 .cfg 文件读取上次保存的打印设置，未找到或读取失败返回 nil
(defun tbp:load-plot-cfg (/ path res)
  (setq path (if (and *TBP-PLOT-CFG-PATH* (findfile *TBP-PLOT-CFG-PATH*))
               *TBP-PLOT-CFG-PATH*
               (findfile (tbp:fallback-plot-cfg-path))))
  (if (null path)
    nil
    (progn
      (setq *TBP-LOADED-PLOT-CFG* nil)
      (if vl-catch-all-apply
        (setq res (vl-catch-all-apply 'load (list path nil)))
        (setq res (load path nil))
      )
      (if (and *TBP-LOADED-PLOT-CFG* (listp *TBP-LOADED-PLOT-CFG*))
        *TBP-LOADED-PLOT-CFG*
        nil
      )
    )
  )
)


;;; ============================================================================
;;; PDF 3 档字体处理与样式诊断引擎（纯 AutoLISP，打印后/异常时自动还原）
;;;   mode = 0: 保留 CAD 原字体（仅设 PDFSHX=0，绝不修改任何 STYLE，仅输出诊断表）
;;;   mode = 1: 仅修复缺失字体（本机已有的正常字体不动，缺失字体按原风格就近匹配）
;;;   mode = 2: 强制转 SHX 矢量（乱码兜底，全部风险样式临时转 SHX 矢量输出）
;;; ============================================================================

;; 安全设置系统变量（捕获 macOS 下可能被拒绝的变量设置），成功返回旧值，否则 nil
(defun tbp:safe-setvar (vname val / cur res)
  (setq cur (getvar vname))
  (if (not (null cur))
    (if vl-catch-all-apply
      (progn
        (setq res (vl-catch-all-apply 'setvar (list vname val)))
        (if (and vl-catch-all-error-p (vl-catch-all-error-p res))
          nil
          cur
        )
      )
      (progn
        (setvar vname val)
        cur
      )
    )
    nil
  )
)

;; 依次检测支持路径中首个存在的字体文件
(defun tbp:find-first-file (names / found)
  (setq found nil)
  (while (and names (null found))
    (if (findfile (car names))
      (setq found (car names))
    )
    (setq names (cdr names))
  )
  found
)

;; 不区分大小写判断字符串是否以指定后缀结尾
(defun tbp:ends-with-ci (s suffix / slen suflen)
  (if (or (null s) (null suffix))
    nil
    (progn
      (setq slen (strlen s) suflen (strlen suffix))
      (and (>= slen suflen)
           (= (strcase (substr s (1+ (- slen suflen)))) (strcase suffix)))
    )
  )
)

;; 从 STYLE 实体 XDATA (-3 "ACAD") 中提取 TrueType 字体家族名称（如 "SimSun" / "Songti SC"）
(defun tbp:get-style-ttf-family (ed / xd acad-xd item found)
  (setq xd (cdr (assoc -3 ed))
        found "")
  (if xd
    (progn
      (setq acad-xd (cdr (assoc "ACAD" xd)))
      (foreach item acad-xd
        (if (and (= found "") (= (car item) 1000) (= (type (cdr item)) 'STR))
          (setq found (cdr item))
        )
      )
    )
  )
  found
)

;; 根据原字体风格就近匹配 macOS 原生同款中文字体: (family-name . file-name)
(defun tbp:macos-ttf-for-style (f3 fam / up)
  (setq up (strcase (strcat (if f3 f3 "") " " (if fam fam ""))))
  (cond
    ((or (tbp:substr-pos "HEI" up) (tbp:substr-pos "YAHEI" up) (tbp:substr-pos "MSYH" up)
         (tbp:substr-pos "黑" up)  (tbp:substr-pos "雅黑" up))
     '("STHeiti" . "STHeiti Light.ttc"))
    ((or (tbp:substr-pos "FANG" up) (tbp:substr-pos "仿宋" up))
     '("STFangsong" . "Songti.ttc"))
    ((or (tbp:substr-pos "KAI" up) (tbp:substr-pos "楷" up))
     '("STKaiti" . "Kaiti.ttc"))
    (T
     '("Songti SC" . "Songti.ttc"))
  )
)

;; 判断是否属于本机缺失的字体样式（缺失 SHX / 缺失大字体 / Windows 专有未装中文字体）
(defun tbp:is-missing-font-style (f3 f4 fam / up win-only)
  (setq f3 (tbp:trim f3)
        f4 (tbp:trim f4)
        up (strcase (strcat f3 " " (if fam fam "")))
        win-only nil)
  (foreach kw '("SIMSUN" "NSIMSUN" "SIMHEI" "FANGSONG" "KAITI" "GB2312" "MSYH"
                "宋体" "仿宋" "黑体" "楷体" "微软雅黑" "隶书" "幼圆")
    (if (tbp:substr-pos kw up) (setq win-only T))
  )
  (cond
    ((= f3 "") T)
    ((tbp:ends-with-ci f3 ".SHX")
     (or (null (findfile f3))
         (and (/= f4 "") (null (findfile f4))))
    )
    (T
     ;; TrueType：仅当命中 Windows 专有字体名且在支持路径找不到对应字体文件时视为缺失
     (and win-only (null (findfile f3)))
    )
  )
)

;; 判断一个 STYLE 文字样式是否存在 macOS PDF 乱码风险（用于模式 2 强制转矢量兜底）
(defun tbp:is-risky-pdf-style (f3 f4 has-xdata)
  (setq f3 (tbp:trim f3)
        f4 (tbp:trim f4))
  (or has-xdata
      (= f3 "")
      (not (tbp:ends-with-ci f3 ".SHX"))
      (null (findfile f3))
      (and (/= f4 "") (null (findfile f4)))
  )
)

;; 打印前准备 PDF 字体环境（支持 mode = 0/1/2）
;; 返回 state = (list old-pdfshx saved-style-list) 供打印完毕或 *error* 自动还原
(defun tbp:prepare-pdf-fonts (mode / old-pdfshx big-shx asc-shx use-shx-p
                                     st sty-name flag sty-ent ed f3 f4 fam has-xd
                                     new-ed saved total-stys fixed-cnt has-acad
                                     is-shx-sty target-ttf)
  (setq old-pdfshx (tbp:safe-setvar "PDFSHX" 0)
        big-shx    (tbp:find-first-file
                     '("gbcbig.shx" "hztxt.shx" "china.shx" "hzfs.shx"
                       "tssdchn.shx" "ht.shx" "fs.shx" "khz.shx" "hzdx.shx"
                       "bigfont.shx" "extfont2.shx"))
        asc-shx    (tbp:find-first-file
                     '("simplex.shx" "txt.shx" "romans.shx" "gbenor.shx"
                       "tssdeng.shx" "isocp.shx"))
        use-shx-p  (and asc-shx big-shx)
        has-acad   (not (null (tblsearch "APPID" "ACAD")))
        saved      nil
        total-stys 0
        fixed-cnt  0)

  (princ (strcat "\n[PDF字体模式] "
                 (cond
                   ((= mode 0) "保留CAD原字体 (仅设 PDFSHX=0，不改动任何文字样式)")
                   ((= mode 1) "仅修复缺失字体 (保留已有正常字体，缺失按同风格临时匹配)")
                   (T          "强制转SHX矢量 (乱码兜底，打印后自动还原)")
                 )))

  (setq st (tblnext "STYLE" T))
  (while st
    (setq sty-name (cdr (assoc 2 st))
          flag     (if (assoc 70 st) (cdr (assoc 70 st)) 0))
    (if (and sty-name (/= sty-name "")
             (= 0 (logand flag 1))
             (null (tbp:substr-pos "|" sty-name)))
      (progn
        (setq total-stys (1+ total-stys)
              sty-ent    (tblobjname "STYLE" sty-name))
        (if sty-ent
          (progn
            (setq ed     (entget sty-ent '("ACAD"))
                  f3     (if (assoc 3 ed) (cdr (assoc 3 ed)) "")
                  f4     (if (assoc 4 ed) (cdr (assoc 4 ed)) "")
                  fam    (tbp:get-style-ttf-family ed)
                  has-xd (not (null (assoc -3 ed)))
                  is-shx-sty (tbp:ends-with-ci (tbp:trim f3) ".SHX"))

            (cond
              ;; 模式 0：严格保留 CAD 原字体，仅输出样式诊断清单
              ((= mode 0)
               (princ (strcat "\n  [样式诊断] " sty-name
                              " | 字体:" (if (/= fam "") fam f3)
                              (if (/= f4 "") (strcat " + 大字体:" f4) "")
                              (if (tbp:is-missing-font-style f3 f4 fam) " [本机可能缺失]" " [原字体]")))
              )

              ;; 模式 1：仅修复确实缺失的字体，已有正常字体绝不动
              ((= mode 1)
               (if (tbp:is-missing-font-style f3 f4 fam)
                 (progn
                   (setq saved (cons (list sty-ent ed) saved))
                   (if (and is-shx-sty use-shx-p)
                     (progn
                       (setq new-ed
                         (mapcar
                           '(lambda (pair)
                              (cond
                                ((= (car pair) 3) (cons 3 (if (findfile f3) f3 asc-shx)))
                                ((= (car pair) 4) (cons 4 (if (and (/= f4 "") (findfile f4)) f4 big-shx)))
                                (T pair)
                              )
                            )
                           ed
                         )
                       )
                       (if (entmod new-ed)
                         (progn
                           (setq fixed-cnt (1+ fixed-cnt))
                           (princ (strcat "\n  [补全缺失SHX] " sty-name " -> "
                                          (if (findfile f3) f3 asc-shx) ","
                                          (if (and (/= f4 "") (findfile f4)) f4 big-shx)))
                         )
                       )
                     )
                     (if has-acad
                       (progn
                         (setq target-ttf (tbp:macos-ttf-for-style f3 fam))
                         (setq new-ed
                           (mapcar
                             '(lambda (pair)
                                (cond
                                  ((= (car pair) 3)  (cons 3 (cdr target-ttf)))
                                  ((= (car pair) 4)  (cons 4 ""))
                                  ((= (car pair) -3) (list -3 (list "ACAD" (cons 1000 (car target-ttf)) '(1071 . 34))))
                                  (T pair)
                                )
                              )
                             ed
                           )
                         )
                         (if (not has-xd)
                           (setq new-ed (append new-ed (list (list -3 (list "ACAD" (cons 1000 (car target-ttf)) '(1071 . 34))))))
                         )
                         (if (entmod new-ed)
                           (progn
                             (setq fixed-cnt (1+ fixed-cnt))
                             (princ (strcat "\n  [同风格匹配TTF] " sty-name
                                            " (" (if (/= fam "") fam f3) " -> " (car target-ttf) ")"))
                           )
                         )
                       )
                     )
                   )
                 )
                 (princ (strcat "\n  [保留原样] " sty-name " (" (if (/= fam "") fam f3) ")"))
               )
              )

              ;; 模式 2：强制转 SHX 矢量兜底
              (T
               (if (tbp:is-risky-pdf-style f3 f4 has-xd)
                 (progn
                   (setq saved (cons (list sty-ent ed) saved))
                   (if use-shx-p
                     (progn
                       (setq new-ed
                         (mapcar
                           '(lambda (pair)
                              (cond
                                ((= (car pair) 3)  (cons 3 asc-shx))
                                ((= (car pair) 4)  (cons 4 big-shx))
                                ((= (car pair) -3) '(-3 ("ACAD")))
                                (T pair)
                              )
                            )
                           ed
                         )
                       )
                       (if (entmod new-ed)
                         (progn
                           (setq fixed-cnt (1+ fixed-cnt))
                           (princ (strcat "\n  [强制矢量SHX] " sty-name
                                          " (" (if (/= fam "") fam f3) " -> " asc-shx "," big-shx ")"))
                         )
                       )
                     )
                     (if has-acad
                       (progn
                         (setq target-ttf (tbp:macos-ttf-for-style f3 fam))
                         (setq new-ed
                           (mapcar
                             '(lambda (pair)
                                (cond
                                  ((= (car pair) 3)  (cons 3 (cdr target-ttf)))
                                  ((= (car pair) 4)  (cons 4 ""))
                                  ((= (car pair) -3) (list -3 (list "ACAD" (cons 1000 (car target-ttf)) '(1071 . 34))))
                                  (T pair)
                                )
                              )
                             ed
                           )
                         )
                         (if (not has-xd)
                           (setq new-ed (append new-ed (list (list -3 (list "ACAD" (cons 1000 (car target-ttf)) '(1071 . 34))))))
                         )
                         (if (entmod new-ed)
                           (progn
                             (setq fixed-cnt (1+ fixed-cnt))
                             (princ (strcat "\n  [回退原生TTF] " sty-name " -> " (car target-ttf)))
                           )
                         )
                       )
                     )
                   )
                 )
               )
              )
            )
          )
        )
      )
    )
    (setq st (tblnext "STYLE"))
  )

  (if (> fixed-cnt 0)
    (progn
      (princ (strcat "\n[PDF字体模式] 共临时调整 " (itoa fixed-cnt) " / " (itoa total-stys)
                     " 个文字样式，打印完毕将自动还原原图。"))
      (if command-s
        (command-s "_.REGEN")
        (command "_.REGEN")
      )
    )
    (princ (strcat "\n[PDF字体模式] 已保留全部 " (itoa total-stys) " 个原始文字样式。"))
  )
  (list old-pdfshx saved)
)

;; 还原打印前临时修改的文字样式表与 PDFSHX 变量
(defun tbp:restore-pdf-fonts (state / old-pdfshx saved item restored)
  (if state
    (progn
      (setq old-pdfshx (nth 0 state)
            saved      (nth 1 state)
            restored   0)
      (foreach item saved
        (if (entmod (nth 1 item))
          (setq restored (1+ restored))
        )
      )
      (if (> restored 0)
        (progn
          (if command-s
            (command-s "_.REGEN")
            (command "_.REGEN")
          )
          (princ (strcat "\n[PDF字体模式] 已自动还原 " (itoa restored) " 个原始文字样式。"))
        )
      )
      (if (not (null old-pdfshx))
        (tbp:safe-setvar "PDFSHX" old-pdfshx)
      )
    )
  )
)


;;; ============================================================================
;;; DCL 面板加载函数
;;; 优先加载同目录 UTF-8 中文 DCL 文件；若找不到或加载失败，则回退生成纯 ASCII 临时 DCL
;;; （避免 Mac AutoLISP write-line 将中文转写为 \U+XXXX 导致 DCL 词法解析报错）
;;; ============================================================================

(defun tbp:get-temp-dcl-path (/ dir last-ch)
  (setq dir (getvar "TEMPPREFIX"))
  (if (or (null dir) (= dir ""))
    (setq dir "/tmp/")
    (progn
      (setq last-ch (substr dir (strlen dir) 1))
      (if (and (/= last-ch "/") (/= last-ch "\\"))
        (setq dir (strcat dir "/"))
      )
    )
  )
  (strcat dir "BatchTitleBlockPanel_ascii.dcl")
)

(defun tbp:write-ascii-dcl (filepath / fp)
  (setq fp (open filepath "w"))
  (if (not fp)
    nil
    (progn
      (foreach line
        '(
          "tb_panel : dialog {"
          "  label = \"Title Block Batch Editor (macOS)\";"
          "  : boxed_column {"
          "    label = \"Attribute Tag Mapping\";"
          "    : row {"
          "      : popup_list {"
          "        key = \"pop_no\";"
          "        label = \"Dwg No:\";"
          "        edit_width = 16;"
          "      }"
          "      : spacer { width = 1; }"
          "      : popup_list {"
          "        key = \"pop_name\";"
          "        label = \"Dwg Name:\";"
          "        edit_width = 16;"
          "      }"
          "      : spacer { width = 1; }"
          "      : popup_list {"
          "        key = \"pop_proj\";"
          "        label = \"Project:\";"
          "        edit_width = 16;"
          "      }"
          "    }"
          "    : row {"
          "      : popup_list {"
          "        key = \"pop_size\";"
          "        label = \"Sheet Size:\";"
          "        edit_width = 16;"
          "      }"
          "      : spacer { width = 1; }"
          "      : popup_list {"
          "        key = \"pop_date\";"
          "        label = \"Date:\";"
          "        edit_width = 16;"
          "      }"
          "      : spacer { width = 26; }"
          "    }"
          "  }"
          "  : boxed_column {"
          "    key = \"grp_list\";"
          "    label = \"Title Block List (* Modified | No | DwgNo | Size | Date | Name | Project)\";"
          "    : row {"
          "      : list_box {"
          "        key = \"blk_list\";"
          "        width = 96;"
          "        height = 10;"
          "        fixed_width_font = true;"
          "      }"
          "      : column {"
          "        : button {"
          "          key = \"btn_up\";"
          "          label = \"Move Up\";"
          "          width = 12;"
          "          fixed_width = true;"
          "        }"
          "        : button {"
          "          key = \"btn_down\";"
          "          label = \"Move Down\";"
          "          width = 12;"
          "          fixed_width = true;"
          "        }"
          "        : spacer { height = 1; }"
          "        : button {"
          "          key = \"btn_zoom\";"
          "          label = \"Zoom Block\";"
          "          width = 12;"
          "          fixed_width = true;"
          "        }"
          "        : spacer { height = 1; }"
          "        : button {"
          "          key = \"btn_reset_cur\";"
          "          label = \"Reset Row\";"
          "          width = 12;"
          "          fixed_width = true;"
          "        }"
          "        : button {"
          "          key = \"btn_reset\";"
          "          label = \"Reset All\";"
          "          width = 12;"
          "          fixed_width = true;"
          "        }"
          "        : spacer { height = 1; }"
          "      }"
          "    }"
          "  }"
          "  : boxed_column {"
          "    label = \"Edit Selected Title Block (Enter in Name jumps to Next)\";"
          "    : row {"
          "      : edit_box {"
          "        key = \"edit_no\";"
          "        label = \"Dwg No:\";"
          "        edit_width = 28;"
          "        edit_limit = 120;"
          "      }"
          "      : spacer { width = 2; }"
          "      : button {"
          "        key = \"btn_prev\";"
          "        label = \"Prev\";"
          "        width = 12;"
          "        fixed_width = true;"
          "      }"
          "      : button {"
          "        key = \"btn_next\";"
          "        label = \"Next\";"
          "        width = 12;"
          "        fixed_width = true;"
          "      }"
          "    }"
          "    : row {"
          "      : edit_box {"
          "        key = \"edit_name\";"
          "        label = \"Dwg Name:\";"
          "        edit_width = 58;"
          "        edit_limit = 250;"
          "      }"
          "      : edit_box {"
          "        key = \"edit_name_h\";"
          "        label = \"H:\";"
          "        edit_width = 7;"
          "        edit_limit = 16;"
          "      }"
          "      : button {"
          "        key = \"btn_name_h_all\";"
          "        label = \"H to All\";"
          "        width = 10;"
          "        fixed_width = true;"
          "      }"
          "    }"
          "    : row {"
          "      : edit_box {"
          "        key = \"edit_proj\";"
          "        label = \"Project:\";"
          "        edit_width = 36;"
          "        edit_limit = 250;"
          "      }"
          "      : button {"
          "        key = \"btn_proj_all\";"
          "        label = \"Apply All\";"
          "        width = 10;"
          "        fixed_width = true;"
          "      }"
          "      : button {"
          "        key = \"btn_proj_from\";"
          "        label = \"Apply Down\";"
          "        width = 10;"
          "        fixed_width = true;"
          "      }"
          "      : edit_box {"
          "        key = \"edit_proj_h\";"
          "        label = \"H:\";"
          "        edit_width = 7;"
          "        edit_limit = 16;"
          "      }"
          "      : button {"
          "        key = \"btn_proj_h_all\";"
          "        label = \"H to All\";"
          "        width = 10;"
          "        fixed_width = true;"
          "      }"
          "    }"
          "    : row {"
          "      : edit_box {"
          "        key = \"edit_size\";"
          "        label = \"Sheet Size:\";"
          "        edit_width = 20;"
          "        edit_limit = 80;"
          "      }"
          "      : popup_list {"
          "        key = \"pop_size_pre\";"
          "        label = \"Preset:\";"
          "        edit_width = 12;"
          "      }"
          "      : spacer { width = 1; }"
          "      : button {"
          "        key = \"btn_size_all\";"
          "        label = \"Apply All\";"
          "        width = 11;"
          "        fixed_width = true;"
          "      }"
          "      : button {"
          "        key = \"btn_size_from\";"
          "        label = \"Apply Down\";"
          "        width = 11;"
          "        fixed_width = true;"
          "      }"
          "    }"
          "    : row {"
          "      : edit_box {"
          "        key = \"edit_date\";"
          "        label = \"Date:\";"
          "        edit_width = 22;"
          "        edit_limit = 80;"
          "      }"
          "      : button {"
          "        key = \"btn_date_now\";"
          "        label = \"Now(YYYY.MM)\";"
          "        width = 15;"
          "        fixed_width = true;"
          "      }"
          "      : spacer { width = 1; }"
          "      : button {"
          "        key = \"btn_date_all\";"
          "        label = \"Apply All\";"
          "        width = 11;"
          "        fixed_width = true;"
          "      }"
          "      : button {"
          "        key = \"btn_date_from\";"
          "        label = \"Apply Down\";"
          "        width = 11;"
          "        fixed_width = true;"
          "      }"
          "    }"
          "  }"
          "  : boxed_row {"
          "    label = \"Auto Fit Text (Width Factor -> 0.70, then Scale Height)\";"
          "    : popup_list {"
          "      key = \"pop_name_fit\";"
          "      label = \"Auto Name:\";"
          "      edit_width = 9;"
          "    }"
          "    : edit_box {"
          "      key = \"edit_name_maxw\";"
          "      label = \"BoxW:\";"
          "      edit_width = 8;"
          "      edit_limit = 20;"
          "    }"
          "    : button {"
          "      key = \"btn_meas_name_w\";"
          "      label = \"Pick W\";"
          "      width = 10;"
          "      fixed_width = true;"
          "    }"
          "    : spacer { width = 1; }"
          "    : popup_list {"
          "      key = \"pop_proj_fit\";"
          "      label = \"Auto Proj:\";"
          "      edit_width = 9;"
          "    }"
          "    : edit_box {"
          "      key = \"edit_proj_maxw\";"
          "      label = \"BoxW:\";"
          "      edit_width = 8;"
          "      edit_limit = 20;"
          "    }"
          "    : button {"
          "      key = \"btn_meas_proj_w\";"
          "      label = \"Pick W\";"
          "      width = 10;"
          "      fixed_width = true;"
          "    }"
          "  }"
          "  : boxed_column {"
          "    label = \"Batch Drawing No Increment\";"
          "    : row {"
          "      : edit_box {"
          "        key = \"inc_start\";"
          "        label = \"Start No:\";"
          "        edit_width = 18;"
          "        edit_limit = 80;"
          "      }"
          "      : edit_box {"
          "        key = \"inc_step\";"
          "        label = \"Step:\";"
          "        edit_width = 6;"
          "        edit_limit = 10;"
          "      }"
          "      : button {"
          "        key = \"btn_inc_all\";"
          "        label = \"Inc All\";"
          "        width = 12;"
          "        fixed_width = true;"
          "      }"
          "      : button {"
          "        key = \"btn_inc_from\";"
          "        label = \"Inc From Current\";"
          "        width = 16;"
          "        fixed_width = true;"
          "      }"
          "    }"
          "  }"
          "  : text {"
          "    key = \"status_txt\";"
          "    label = \"Select a row to edit title block attributes.\";"
          "    width = 108;"
          "  }"
          "  : row {"
          "    : spacer { width = 18; }"
          "    : button {"
          "      key = \"btn_ok\";"
          "      label = \"Update Blocks\";"
          "      width = 16;"
          "      fixed_width = true;"
          "    }"
          "    : spacer { width = 3; }"
          "    : button {"
          "      key = \"btn_plot\";"
          "      label = \"Batch Plot...\";"
          "      width = 16;"
          "      fixed_width = true;"
          "    }"
          "    : spacer { width = 3; }"
          "    : button {"
          "      key = \"btn_cancel\";"
          "      label = \"Cancel\";"
          "      width = 14;"
          "      fixed_width = true;"
          "      is_cancel = true;"
          "    }"
          "    : spacer { width = 18; }"
          "  }"
          "}"
          "tb_plot_panel : dialog {"
          "  label = \"Batch Plot Settings (macOS)\";"
          "  : text {"
          "    key = \"plt_info\";"
          "    label = \"Title block plot summary\";"
          "    width = 88;"
          "  }"
          "  : boxed_column {"
          "    label = \"Pre-Plot and PDF Font Mode\";"
          "    : row {"
          "      : popup_list {"
          "        key = \"pop_plt_save\";"
          "        label = \"Update Blocks:\";"
          "        edit_width = 22;"
          "      }"
          "      : spacer { width = 1; }"
          "      : popup_list {"
          "        key = \"pop_plt_fixfont\";"
          "        label = \"PDF Font Mode:\";"
          "        edit_width = 28;"
          "      }"
          "    }"
          "  }"
          "  : boxed_column {"
          "    label = \"Plot Range\";"
          "    : row {"
          "      : popup_list {"
          "        key = \"pop_plt_scope\";"
          "        label = \"Scope:\";"
          "        edit_width = 26;"
          "      }"
          "      : spacer { width = 2; }"
          "      : edit_box {"
          "        key = \"edit_plt_from\";"
          "        label = \"From:\";"
          "        edit_width = 6;"
          "        edit_limit = 6;"
          "      }"
          "      : edit_box {"
          "        key = \"edit_plt_to\";"
          "        label = \"To:\";"
          "        edit_width = 6;"
          "        edit_limit = 6;"
          "      }"
          "    }"
          "  }"
          "  : boxed_column {"
          "    label = \"Device and Paper Settings\";"
          "    : row {"
          "      : popup_list {"
          "        key = \"pop_plt_mode\";"
          "        label = \"Mode:\";"
          "        edit_width = 18;"
          "      }"
          "      : spacer { width = 1; }"
          "      : popup_list {"
          "        key = \"pop_plt_dev_pre\";"
          "        label = \"Preset:\";"
          "        edit_width = 36;"
          "      }"
          "    }"
          "    : edit_box {"
          "      key = \"edit_plt_dev\";"
          "      label = \"Device:\";"
          "      edit_width = 68;"
          "      edit_limit = 160;"
          "    }"
          "    : row {"
          "      : popup_list {"
          "        key = \"pop_plt_auto_paper\";"
          "        label = \"Auto Paper:\";"
          "        edit_width = 26;"
          "      }"
          "      : spacer { width = 1; }"
          "      : popup_list {"
          "        key = \"pop_plt_orient\";"
          "        label = \"Orient:\";"
          "        edit_width = 20;"
          "      }"
          "    }"
          "    : popup_list {"
          "      key = \"pop_plt_paper_pre\";"
          "      label = \"Preset:\";"
          "      edit_width = 68;"
          "    }"
          "    : edit_box {"
          "      key = \"edit_plt_paper\";"
          "      label = \"Paper:\";"
          "      edit_width = 68;"
          "      edit_limit = 160;"
          "    }"
          "    : row {"
          "      : popup_list {"
          "        key = \"pop_plt_scale\";"
          "        label = \"Scale:\";"
          "        edit_width = 16;"
          "      }"
          "      : edit_box {"
          "        key = \"edit_plt_scale\";"
          "        label = \"Value:\";"
          "        edit_width = 10;"
          "        edit_limit = 20;"
          "      }"
          "      : spacer { width = 1; }"
          "      : popup_list {"
          "        key = \"pop_plt_ctb_pre\";"
          "        label = \"CTB:\";"
          "        edit_width = 20;"
          "      }"
          "    }"
          "    : row {"
          "      : edit_box {"
          "        key = \"edit_plt_ctb\";"
          "        label = \"Style:\";"
          "        edit_width = 24;"
          "        edit_limit = 120;"
          "      }"
          "      : popup_list {"
          "        key = \"pop_plt_lw\";"
          "        label = \"Linewt:\";"
          "        edit_width = 9;"
          "      }"
          "      : popup_list {"
          "        key = \"pop_plt_verbose\";"
          "        label = \"CmdLog:\";"
          "        edit_width = 9;"
          "      }"
          "    }"
          "  }"
          "  : boxed_column {"
          "    label = \"PDF Output (PDF mode only)\";"
          "    : edit_box {"
          "      key = \"edit_plt_dir\";"
          "      label = \"Folder:\";"
          "      edit_width = 68;"
          "      edit_limit = 260;"
          "    }"
          "    : row {"
          "      : popup_list {"
          "        key = \"pop_plt_name_rule\";"
          "        label = \"Filename:\";"
          "        edit_width = 24;"
          "      }"
          "      : spacer { width = 1; }"
          "      : popup_list {"
          "        key = \"pop_plt_overwrite\";"
          "        label = \"Overwrite:\";"
          "        edit_width = 22;"
          "      }"
          "    }"
          "  }"
          "  : text {"
          "    key = \"plt_status\";"
          "    label = \"Preview of sheet count and paper matching.\";"
          "    width = 88;"
          "  }"
          "  : row {"
          "    : button {"
          "      key = \"btn_plt_save_cfg\";"
          "      label = \"Save Settings\";"
          "      width = 16;"
          "      fixed_width = true;"
          "    }"
          "    : button {"
          "      key = \"btn_plt_load_cfg\";"
          "      label = \"Load Last\";"
          "      width = 16;"
          "      fixed_width = true;"
          "    }"
          "    : spacer { width = 6; }"
          "    : button {"
          "      key = \"btn_plt_run\";"
          "      label = \"Start Batch Plot\";"
          "      width = 16;"
          "      fixed_width = true;"
          "    }"
          "    : button {"
          "      key = \"btn_plt_back\";"
          "      label = \"Back\";"
          "      width = 14;"
          "      fixed_width = true;"
          "      is_cancel = true;"
          "    }"
          "  }"
          "}"
         )
        (write-line line fp)
      )
      (close fp)
      filepath
    )
  )
)

(defun tbp:load-panel-dcl (/ dcl-file id tmp-file)
  (setq id -1)
  ;; 1. 优先尝试从搜索路径或默认位置加载 UTF-8 中文 DCL 文件
  (setq dcl-file (findfile "BatchTitleBlockPanel.dcl"))
  (if (and (null dcl-file) *TBP-DCL-PATH*)
    (setq dcl-file (findfile *TBP-DCL-PATH*))
  )
  (if dcl-file
    (setq id (load_dialog dcl-file))
  )
  ;; 2. 若外部 UTF-8 DCL 未找到或加载失败，自动生成纯 ASCII 临时 DCL
  (if (< id 0)
    (progn
      (setq tmp-file (tbp:get-temp-dcl-path))
      (if (tbp:write-ascii-dcl tmp-file)
        (setq id (load_dialog tmp-file))
      )
    )
  )
  id
)


;;; ============================================================================
;;; 主命令: GTBP — 图框属性可视化面板批量修改与打印
;;; ============================================================================
(defun c:GTBP (/ *error* old-cmdecho undo-started zoomed-p dcl-id
                 blk-list total all-tags popup-items used-idxs
                 no-pop-idx name-pop-idx proj-pop-idx size-pop-idx date-pop-idx
                 no-tag name-tag proj-tag size-tag date-tag
                 name-fit-on name-norm-maxw proj-fit-on proj-norm-maxw
                 rows cur-idx inc-start inc-step
                 dlg-status plt-status old-ctr old-size loc-blk loc-row
                 p1 p2 meas-d cur-sx
                 pair it
                 ;; 批量打印面板状态
                 plt-save plt-fixfont plt-scope plt-from plt-to plt-mode plt-dev
                 plt-auto-paper plt-paper plt-orient plt-scale-idx plt-scale-val
                 plt-ctb plt-lw plt-verbose plt-dir plt-name-rule plt-overwrite
                 plt-idxs plt-ok-cnt plt-fail-cnt plt-idx plt-row plt-res
                 plt-pdf-path plt-base plt-used-paths plt-step-num plt-total-cnt plt-safe-res
                 pdf-font-state
                 ;; 内部局部辅助函数
                 init-yn-popup init-onfirst-popup read-onfirst-popup
                 tag-for-key field-label-cn find-dup-tag
                 calc-effective-text-fit row-dirty-p count-dirty-rows
                 count-autofit-rows validate-autofit-inputs
                 format-row-line rebuild-rows reload-field-from-blocks
                 refresh-list refresh-single-row
                 load-editor-fields save-editor-fields sync-enable-states
                 apply-field-batch apply-height-all do-increment focus-first-enabled-edit
                 apply-updates-to-blocks run-plot-dialog
                 build-plot-cfg-alist apply-plot-cfg-alist apply-plot-vars-to-ui
                 sync-plot-vars-from-ui sync-plot-enable-states update-plot-status-preview)

  ;; 错误与清理函数
  (defun *error* (msg / e)
    (if *tbp-hl-list*
      (progn
        (foreach e *tbp-hl-list* (redraw e 4))
        (setq *tbp-hl-list* nil)
      )
    )
    (if (and dcl-id (>= dcl-id 0))
      (unload_dialog dcl-id)
    )
    (while (> (getvar "CMDACTIVE") 0) (command))
    (if pdf-font-state
      (progn
        (tbp:restore-pdf-fonts pdf-font-state)
        (setq pdf-font-state nil)
      )
    )
    (if (and zoomed-p old-ctr old-size)
      (command "_.ZOOM" "_C" "_non" old-ctr old-size)
    )
    (if undo-started
      (command "_.UNDO" "_End")
    )
    (if old-cmdecho (setvar "CMDECHO" old-cmdecho))
    (if (and msg (not (member msg '("Function cancelled" "quit / exit abort"))))
      (princ (strcat "\n[错误] " msg))
      (princ "\n操作已取消。")
    )
    (princ)
  )

  ;; 初始化二元开关下拉框 (0 = 关闭/否, 1 = 开启/是) — 用于默认关闭项
  (defun init-yn-popup (key off-lbl on-lbl cur-val)
    (start_list key 3)
    (add_list off-lbl)
    (add_list on-lbl)
    (end_list)
    (set_tile key (if (= cur-val "1") "1" "0"))
  )

  ;; 初始化二元开关下拉框 (0 = √ 是/开启, 1 = × 否/关闭) — 默认开启项置顶，确保 macOS 打开即默认选中
  (defun init-onfirst-popup (key on-lbl off-lbl cur-val)
    (start_list key 3)
    (add_list on-lbl)
    (add_list off-lbl)
    (end_list)
    (set_tile key (if (= cur-val "1") "0" "1"))
  )

  ;; 读取「√ 是置顶」下拉框的逻辑值 ("1" 表示开启/是, "0" 表示关闭/否)
  (defun read-onfirst-popup (key / v)
    (setq v (get_tile key))
    (cond
      ((= v "0") "1")
      ((= v "1") "0")
      (T nil)
    )
  )

  ;; 根据字段键获取当前映射的属性标记名
  (defun tag-for-key (key)
    (cond
      ((= key "NO")   no-tag)
      ((= key "NAME") name-tag)
      ((= key "PROJ") proj-tag)
      ((= key "SIZE") size-tag)
      ((= key "DATE") date-tag)
      (T nil)
    )
  )

  (defun field-label-cn (key)
    (cond
      ((= key "NO")   "图号")
      ((= key "NAME") "图名")
      ((= key "PROJ") "工程名")
      ((= key "SIZE") "图纸规格")
      ((= key "DATE") "日期")
      (T key)
    )
  )

  ;; 检查启用的 5 个属性映射中是否存在重复标记（不区分大小写）
  (defun find-dup-tag (/ active seen dup tag tag-up)
    (setq active (list no-tag name-tag proj-tag size-tag date-tag)
          seen nil
          dup nil)
    (foreach tag active
      (if (and tag (not dup))
        (progn
          (setq tag-up (strcase tag))
          (if (member tag-up seen)
            (setq dup tag)
            (setq seen (cons tag-up seen))
          )
        )
      )
    )
    dup
  )

  ;; 计算某行【图名】或【工程名】的最终有效字高与宽度因子 (考虑手动字高 + 超框自动缩字)
  ;; 返回: (list eff-h eff-wfac fit-mode)
  (defun calc-effective-text-fit (r fkey / text base-h base-w sty obl fit-on norm-w sx max-w)
    (setq text   (tbp:row-cur r fkey)
          base-h (tbp:row-cur-num r (strcat fkey "_H") 0.0)
          base-w (tbp:row-cur-num r (strcat fkey "_W") 1.0)
          sty    (tbp:row-orig r (strcat fkey "_STY"))
          obl    (tbp:row-orig-num r (strcat fkey "_OBL") 0.0)
          sx     (tbp:row-orig-num r "SX" 1.0)
          fit-on (if (= fkey "NAME") name-fit-on proj-fit-on)
          norm-w (if (= fkey "NAME") name-norm-maxw proj-norm-maxw))
    (if (and (= fit-on "1") (> norm-w 0.0) (> base-h 0.0))
      (progn
        (setq max-w (* norm-w sx))
        (tbp:calc-autofit text sty base-h base-w obl max-w 0.70 0.45)
      )
      (list base-h base-w nil)
    )
  )

  ;; 判断某一行是否存在任意启用字段（含文字内容、字高或自动缩字）的未提交变更
  (defun row-dirty-p (r / nf pf)
    (setq nf (if name-tag (calc-effective-text-fit r "NAME") nil)
          pf (if proj-tag (calc-effective-text-fit r "PROJ") nil))
    (or (and no-tag   (/= (tbp:row-cur r "NO")   (tbp:row-orig r "NO")))
        (and name-tag (/= (tbp:row-cur r "NAME") (tbp:row-orig r "NAME")))
        (and proj-tag (/= (tbp:row-cur r "PROJ") (tbp:row-orig r "PROJ")))
        (and size-tag (/= (tbp:row-cur r "SIZE") (tbp:row-orig r "SIZE")))
        (and date-tag (/= (tbp:row-cur r "DATE") (tbp:row-orig r "DATE")))
        (and name-tag nf
             (or (> (abs (- (nth 0 nf) (tbp:row-orig-num r "NAME_H" 0.0))) 1e-3)
                 (> (abs (- (nth 1 nf) (tbp:row-orig-num r "NAME_W" 1.0))) 1e-3)))
        (and proj-tag pf
             (or (> (abs (- (nth 0 pf) (tbp:row-orig-num r "PROJ_H" 0.0))) 1e-3)
                 (> (abs (- (nth 1 pf) (tbp:row-orig-num r "PROJ_W" 1.0))) 1e-3))))
  )

  (defun count-dirty-rows (/ cnt r)
    (setq cnt 0)
    (foreach r rows
      (if (row-dirty-p r) (setq cnt (1+ cnt)))
    )
    cnt
  )

  ;; 统计本批图框中触发自动缩字的张数: (list name-fit-cnt proj-fit-cnt)
  (defun count-autofit-rows (/ nc pc r nf pf)
    (setq nc 0 pc 0)
    (foreach r rows
      (if (and name-tag (= name-fit-on "1") (> name-norm-maxw 0.0))
        (progn
          (setq nf (calc-effective-text-fit r "NAME"))
          (if (nth 2 nf) (setq nc (1+ nc)))
        )
      )
      (if (and proj-tag (= proj-fit-on "1") (> proj-norm-maxw 0.0))
        (progn
          (setq pf (calc-effective-text-fit r "PROJ"))
          (if (nth 2 pf) (setq pc (1+ pc)))
        )
      )
    )
    (list nc pc)
  )

  ;; 校验：若勾选了自动缩字但未提供有效格宽，立即拦截并定位焦点，避免静默跳过
  (defun validate-autofit-inputs ()
    (cond
      ((and name-tag (= name-fit-on "1") (<= name-norm-maxw 0.0))
       (set_tile "status_txt"
         "【请完善】已勾选「图名自动缩字」，请先输入图名「格宽」或点击「图上量取」（或取消勾选）！")
       (mode_tile "edit_name_maxw" 2)
       nil
      )
      ((and proj-tag (= proj-fit-on "1") (<= proj-norm-maxw 0.0))
       (set_tile "status_txt"
         "【请完善】已勾选「工程名自动缩字」，请先输入工程名「格宽」或点击「图上量取」（或取消勾选）！")
       (mode_tile "edit_proj_maxw" 2)
       nil
      )
      (T T)
    )
  )

  ;; 格式化单行列表显示文本
  (defun format-row-line (idx r / dirty-mark idx-str no-str size-str date-str name-str proj-str)
    (setq dirty-mark (if (row-dirty-p r) "*" " ")
          idx-str    (tbp:pad-int (1+ idx) 2)
          no-str     (if no-tag   (tbp:row-cur r "NO")   "-")
          size-str   (if size-tag (tbp:row-cur r "SIZE") "-")
          date-str   (if date-tag (tbp:row-cur r "DATE") "-")
          name-str   (if name-tag (tbp:row-cur r "NAME") "-")
          proj-str   (if proj-tag (tbp:row-cur r "PROJ") "-"))
    (strcat dirty-mark idx-str " | "
            (tbp:fit-width no-str   14) " | "
            (tbp:fit-width size-str  8) " | "
            (tbp:fit-width date-str 10) " | "
            (tbp:fit-width name-str 24) " | "
            proj-str)
  )

  ;; 从图框块读取初始行数据: ((blk orig-alist cur-alist) ...)
  (defun rebuild-rows (/ res b n-inf p-inf al)
    (setq res nil)
    (foreach b blk-list
      (setq n-inf (if name-tag (tbp:get-attrib-info b name-tag) (list "" 0.0 1.0 (getvar "TEXTSTYLE") 0.0))
            p-inf (if proj-tag (tbp:get-attrib-info b proj-tag) (list "" 0.0 1.0 (getvar "TEXTSTYLE") 0.0)))
      (setq al
        (list
          (cons "NO"       (if no-tag   (tbp:get-attrib-val b no-tag)   ""))
          (cons "NAME"     (nth 0 n-inf))
          (cons "NAME_H"   (nth 1 n-inf))
          (cons "NAME_W"   (nth 2 n-inf))
          (cons "NAME_STY" (nth 3 n-inf))
          (cons "NAME_OBL" (nth 4 n-inf))
          (cons "PROJ"     (nth 0 p-inf))
          (cons "PROJ_H"   (nth 1 p-inf))
          (cons "PROJ_W"   (nth 2 p-inf))
          (cons "PROJ_STY" (nth 3 p-inf))
          (cons "PROJ_OBL" (nth 4 p-inf))
          (cons "SIZE"     (if size-tag (tbp:get-attrib-val b size-tag) ""))
          (cons "DATE"     (if date-tag (tbp:get-attrib-val b date-tag) ""))
          (cons "SX"       (tbp:get-block-sx b))
        )
      )
      (setq res (cons (list b al al) res))
    )
    (reverse res)
  )

  ;; 切换单个属性下拉框时，仅刷新该字段（及对应字高/宽因子元数据），保留其他字段未提交修改
  (defun reload-field-from-blocks (key / tag new-rows r b inf nr)
    (setq tag (tag-for-key key)
          new-rows nil)
    (foreach r rows
      (setq b (tbp:row-blk r))
      (if (or (= key "NAME") (= key "PROJ"))
        (progn
          (setq inf (if tag (tbp:get-attrib-info b tag) (list "" 0.0 1.0 (getvar "TEXTSTYLE") 0.0))
                nr  (tbp:row-set-both r key (nth 0 inf))
                nr  (tbp:row-set-both nr (strcat key "_H")   (nth 1 inf))
                nr  (tbp:row-set-both nr (strcat key "_W")   (nth 2 inf))
                nr  (tbp:row-set-both nr (strcat key "_STY") (nth 3 inf))
                nr  (tbp:row-set-both nr (strcat key "_OBL") (nth 4 inf))
                new-rows (cons nr new-rows))
        )
        (setq new-rows (cons (tbp:row-set-both r key (if tag (tbp:get-attrib-val b tag) "")) new-rows))
      )
    )
    (setq rows (reverse new-rows))
  )

  ;; 全量刷新 list_box（固定采用操作码 3，修复 macOS AutoCAD 下操作码 1 清空其余列表项的问题）
  (defun refresh-list (/ i r)
    (start_list "blk_list" 3)
    (setq i 0)
    (foreach r rows
      (add_list (format-row-line i r))
      (setq i (1+ i))
    )
    (end_list)
    (set_tile "blk_list" (itoa cur-idx))
  )

  ;; 兼容调用：macOS 下直接全量重建列表以保证所有图框始终完整显示
  (defun refresh-single-row (idx)
    (refresh-list)
  )

  ;; 将当前选中行的数据填充到编辑框，并在状态栏实时提示重复映射、测宽结果或全批缩字统计
  (defun load-editor-fields (/ r dup sx nf pf fit-hint cur-mw cur-bw af-cnts af-sum)
    (setq r   (nth cur-idx rows)
          dup (find-dup-tag)
          sx  (tbp:row-orig-num r "SX" 1.0))
    (set_tile "edit_no"   (tbp:row-cur r "NO"))
    (set_tile "edit_name" (tbp:row-cur r "NAME"))
    (set_tile "edit_proj" (tbp:row-cur r "PROJ"))
    (set_tile "edit_size" (tbp:row-cur r "SIZE"))
    (set_tile "edit_date" (tbp:row-cur r "DATE"))
    (set_tile "edit_name_h" (if name-tag (tbp:fmt-num (tbp:row-cur-num r "NAME_H" 0.0) 2) ""))
    (set_tile "edit_proj_h" (if proj-tag (tbp:fmt-num (tbp:row-cur-num r "PROJ_H" 0.0) 2) ""))
    (set_tile "pop_name_fit" (if (= name-fit-on "1") "1" "0"))
    (set_tile "pop_proj_fit" (if (= proj-fit-on "1") "1" "0"))
    (set_tile "edit_name_maxw" (if (> name-norm-maxw 0.0) (tbp:fmt-num (* name-norm-maxw sx) 2) ""))
    (set_tile "edit_proj_maxw" (if (> proj-norm-maxw 0.0) (tbp:fmt-num (* proj-norm-maxw sx) 2) ""))

    (setq nf (if name-tag (calc-effective-text-fit r "NAME") nil)
          pf (if proj-tag (calc-effective-text-fit r "PROJ") nil)
          fit-hint "")

    ;; 图名自动缩字实时反馈
    (if (and name-tag (= name-fit-on "1"))
      (if (<= name-norm-maxw 0.0)
        (setq fit-hint (strcat fit-hint " | 图名缩字:待填格宽"))
        (if (and nf (nth 2 nf))
          (setq fit-hint
            (strcat fit-hint " | 图名缩字:宽" (tbp:fmt-num (nth 1 nf) 2) "/高" (tbp:fmt-num (nth 0 nf) 2)))
          (progn
            (setq cur-mw (tbp:measure-text-width
                           (tbp:row-cur r "NAME")
                           (tbp:row-orig r "NAME_STY")
                           (tbp:row-cur-num r "NAME_H" 0.0)
                           (tbp:row-cur-num r "NAME_W" 1.0)
                           (tbp:row-orig-num r "NAME_OBL" 0.0))
                  cur-bw (* name-norm-maxw sx))
            (setq fit-hint
              (strcat fit-hint " | 图名宽" (tbp:fmt-num cur-mw 1) "<=" (tbp:fmt-num cur-bw 1) "(不缩)"))
          )
        )
      )
    )

    ;; 工程名自动缩字实时反馈
    (if (and proj-tag (= proj-fit-on "1"))
      (if (<= proj-norm-maxw 0.0)
        (setq fit-hint (strcat fit-hint " | 工程名缩字:待填格宽"))
        (if (and pf (nth 2 pf))
          (setq fit-hint
            (strcat fit-hint " | 工程名缩字:宽" (tbp:fmt-num (nth 1 pf) 2) "/高" (tbp:fmt-num (nth 0 pf) 2)))
          (progn
            (setq cur-mw (tbp:measure-text-width
                           (tbp:row-cur r "PROJ")
                           (tbp:row-orig r "PROJ_STY")
                           (tbp:row-cur-num r "PROJ_H" 0.0)
                           (tbp:row-cur-num r "PROJ_W" 1.0)
                           (tbp:row-orig-num r "PROJ_OBL" 0.0))
                  cur-bw (* proj-norm-maxw sx))
            (setq fit-hint
              (strcat fit-hint " | 工程名宽" (tbp:fmt-num cur-mw 1) "<=" (tbp:fmt-num cur-bw 1) "(不缩)"))
          )
        )
      )
    )

    ;; 全批缩字汇总
    (setq af-sum "")
    (if (or (and name-tag (= name-fit-on "1") (> name-norm-maxw 0.0))
            (and proj-tag (= proj-fit-on "1") (> proj-norm-maxw 0.0)))
      (progn
        (setq af-cnts (count-autofit-rows))
        (setq af-sum (strcat " | 全批缩字:图名" (itoa (nth 0 af-cnts)) "/工程名" (itoa (nth 1 af-cnts))))
      )
    )

    (if dup
      (set_tile "status_txt"
        (strcat "【警告】属性标记「" dup "」被重复映射，请调整为不同属性或「(不修改)」！"))
      (set_tile "status_txt"
        (strcat "第 " (itoa (1+ cur-idx)) "/" (itoa total) " 张"
                " | 原图号:" (if no-tag (tbp:row-orig r "NO") "-")
                fit-hint
                af-sum
                (if (= fit-hint "")
                  (strcat " | 原规格:" (if size-tag (tbp:row-orig r "SIZE") "-")
                          " | 工程名:" (if proj-tag (tbp:row-cur r "PROJ") "-"))
                  "")))
    )
  )

  ;; 将编辑框与复选框内容（含字高与超框格宽设置）实时同步写回当前选中行
  (defun save-editor-fields (/ r sx new-no new-name new-proj new-size new-date
                               raw-nh raw-ph new-nh new-ph raw-nw raw-pw parsed-w
                               ui-nf ui-pf new-r changed fit-changed)
    (setq r  (nth cur-idx rows)
          sx (tbp:row-orig-num r "SX" 1.0)
          fit-changed nil)

    ;; 强制实时读取两个自动缩字开关下拉框状态
    (setq ui-nf (get_tile "pop_name_fit")
          ui-pf (get_tile "pop_proj_fit"))
    (if (and ui-nf (member ui-nf '("0" "1")) (/= ui-nf name-fit-on))
      (setq name-fit-on ui-nf
            *TBP-SESS-NAME-FIT* ui-nf
            fit-changed T)
    )
    (if (and ui-pf (member ui-pf '("0" "1")) (/= ui-pf proj-fit-on))
      (setq proj-fit-on ui-pf
            *TBP-SESS-PROJ-FIT* ui-pf
            fit-changed T)
    )

    ;; 同步超框自动缩字格宽（按当前图框块比例归一化保存）
    (setq raw-nw (tbp:parse-pos-real (get_tile "edit_name_maxw"))
          raw-pw (tbp:parse-pos-real (get_tile "edit_proj_maxw")))
    (if raw-nw
      (progn
        (setq parsed-w (/ raw-nw sx))
        (if (> (abs (- parsed-w name-norm-maxw)) 1e-4)
          (setq name-norm-maxw parsed-w
                *TBP-SESS-NAME-MAXW* parsed-w
                fit-changed T)
        )
      )
      (if (and (= (tbp:trim (get_tile "edit_name_maxw")) "") (> name-norm-maxw 0.0))
        (setq name-norm-maxw 0.0
              *TBP-SESS-NAME-MAXW* 0.0
              fit-changed T)
      )
    )
    (if raw-pw
      (progn
        (setq parsed-w (/ raw-pw sx))
        (if (> (abs (- parsed-w proj-norm-maxw)) 1e-4)
          (setq proj-norm-maxw parsed-w
                *TBP-SESS-PROJ-MAXW* parsed-w
                fit-changed T)
        )
      )
      (if (and (= (tbp:trim (get_tile "edit_proj_maxw")) "") (> proj-norm-maxw 0.0))
        (setq proj-norm-maxw 0.0
              *TBP-SESS-PROJ-MAXW* 0.0
              fit-changed T)
      )
    )

    ;; 读取文本与字高
    (setq new-no   (if no-tag   (get_tile "edit_no")   (tbp:row-cur r "NO"))
          new-name (if name-tag (get_tile "edit_name") (tbp:row-cur r "NAME"))
          new-proj (if proj-tag (get_tile "edit_proj") (tbp:row-cur r "PROJ"))
          new-size (if size-tag (get_tile "edit_size") (tbp:row-cur r "SIZE"))
          new-date (if date-tag (get_tile "edit_date") (tbp:row-cur r "DATE"))
          raw-nh   (if name-tag (tbp:parse-pos-real (get_tile "edit_name_h")) nil)
          raw-ph   (if proj-tag (tbp:parse-pos-real (get_tile "edit_proj_h")) nil)
          new-nh   (if raw-nh raw-nh (tbp:row-cur-num r "NAME_H" 0.0))
          new-ph   (if raw-ph raw-ph (tbp:row-cur-num r "PROJ_H" 0.0)))

    (setq changed (or (/= new-no   (tbp:row-cur r "NO"))
                      (/= new-name (tbp:row-cur r "NAME"))
                      (/= new-proj (tbp:row-cur r "PROJ"))
                      (/= new-size (tbp:row-cur r "SIZE"))
                      (/= new-date (tbp:row-cur r "DATE"))
                      (> (abs (- new-nh (tbp:row-cur-num r "NAME_H" 0.0))) 1e-4)
                      (> (abs (- new-ph (tbp:row-cur-num r "PROJ_H" 0.0))) 1e-4)))
    (if changed
      (progn
        (setq new-r r
              new-r (tbp:row-set-cur new-r "NO"     new-no)
              new-r (tbp:row-set-cur new-r "NAME"   new-name)
              new-r (tbp:row-set-cur new-r "PROJ"   new-proj)
              new-r (tbp:row-set-cur new-r "SIZE"   new-size)
              new-r (tbp:row-set-cur new-r "DATE"   new-date)
              new-r (tbp:row-set-cur new-r "NAME_H" new-nh)
              new-r (tbp:row-set-cur new-r "PROJ_H" new-ph)
              rows  (tbp:replace-nth rows cur-idx new-r))
        (refresh-list)
      )
      (if fit-changed (refresh-list))
    )
  )

  ;; 根据各字段映射状态及复选框勾选状态启用或禁用对应控件
  (defun sync-enable-states (/ dis-no dis-name dis-proj dis-size dis-date dis-nmw dis-pmw)
    (setq dis-no   (if no-tag   0 1)
          dis-name (if name-tag 0 1)
          dis-proj (if proj-tag 0 1)
          dis-size (if size-tag 0 1)
          dis-date (if date-tag 0 1)
          dis-nmw  (if (and name-tag (= name-fit-on "1")) 0 1)
          dis-pmw  (if (and proj-tag (= proj-fit-on "1")) 0 1))
    (mode_tile "edit_no"         dis-no)
    (mode_tile "inc_start"       dis-no)
    (mode_tile "inc_step"        dis-no)
    (mode_tile "btn_inc_all"     dis-no)
    (mode_tile "btn_inc_from"    dis-no)
    (mode_tile "edit_name"       dis-name)
    (mode_tile "edit_name_h"     dis-name)
    (mode_tile "btn_name_h_all"  dis-name)
    (mode_tile "pop_name_fit"    dis-name)
    (mode_tile "edit_name_maxw"  dis-nmw)
    (mode_tile "btn_meas_name_w" dis-name)
    (mode_tile "edit_proj"       dis-proj)
    (mode_tile "btn_proj_all"    dis-proj)
    (mode_tile "btn_proj_from"   dis-proj)
    (mode_tile "edit_proj_h"     dis-proj)
    (mode_tile "btn_proj_h_all"  dis-proj)
    (mode_tile "pop_proj_fit"    dis-proj)
    (mode_tile "edit_proj_maxw"  dis-pmw)
    (mode_tile "btn_meas_proj_w" dis-proj)
    (mode_tile "edit_size"       dis-size)
    (mode_tile "pop_size_pre"    dis-size)
    (mode_tile "btn_size_all"    dis-size)
    (mode_tile "btn_size_from"   dis-size)
    (mode_tile "edit_date"       dis-date)
    (mode_tile "btn_date_now"    dis-date)
    (mode_tile "btn_date_all"    dis-date)
    (mode_tile "btn_date_from"   dis-date)
  )

  ;; 双击列表项时将焦点移至首个已启用的编辑框
  (defun focus-first-enabled-edit ()
    (cond
      (name-tag (mode_tile "edit_name" 2))
      (no-tag   (mode_tile "edit_no"   2))
      (proj-tag (mode_tile "edit_proj" 2))
      (size-tag (mode_tile "edit_size" 2))
      (date-tag (mode_tile "edit_date" 2))
    )
  )

  ;; 将当前选中行的指定字段值批量应用到全部 (start-row=0) 或当前项向下 (start-row=cur-idx)
  (defun apply-field-batch (key start-row / val i cnt new-rows r)
    (save-editor-fields)
    (if (null (tag-for-key key))
      (set_tile "status_txt" (strcat "【提示】" (field-label-cn key) "尚未映射属性标记。"))
      (progn
        (setq val (tbp:row-cur (nth cur-idx rows) key)
              i 0
              cnt 0
              new-rows nil)
        (foreach r rows
          (if (>= i start-row)
            (setq new-rows (cons (tbp:row-set-cur r key val) new-rows)
                  cnt (1+ cnt))
            (setq new-rows (cons r new-rows))
          )
          (setq i (1+ i))
        )
        (setq rows (reverse new-rows))
        (refresh-list)
        (load-editor-fields)
        (set_tile "status_txt"
          (strcat "已将" (field-label-cn key) "「" val "」应用到 "
                  (if (= start-row 0) "全部 " "当前项及以下 ")
                  (itoa cnt) " 个图框，确认无误请点击「更新到图框」。"))
      )
    )
  )

  ;; 将当前选中行的图名或工程名字高应用到全部图框
  (defun apply-height-all (fkey / h-key h-val new-rows r)
    (save-editor-fields)
    (setq h-key (strcat fkey "_H")
          h-val (tbp:parse-pos-real (get_tile (if (= fkey "NAME") "edit_name_h" "edit_proj_h"))))
    (cond
      ((null (tag-for-key fkey))
       (set_tile "status_txt" (strcat "【提示】" (field-label-cn fkey) "尚未映射属性标记。"))
      )
      ((null h-val)
       (set_tile "status_txt" (strcat "【提示】请输入大于 0 的有效" (field-label-cn fkey) "字高。"))
       (mode_tile (if (= fkey "NAME") "edit_name_h" "edit_proj_h") 2)
      )
      (T
       (setq new-rows nil)
       (foreach r rows
         (setq new-rows (cons (tbp:row-set-cur r h-key h-val) new-rows))
       )
       (setq rows (reverse new-rows))
       (refresh-list)
       (load-editor-fields)
       (set_tile "status_txt"
         (strcat "已将" (field-label-cn fkey) "字高「" (tbp:fmt-num h-val 2)
                 "」应用到全部 " (itoa total) " 个图框。"))
      )
    )
  )

  ;; 执行图号批量递增
  (defun do-increment (start-row / s-start s-step parsed step-val i new-rows r gen-no cnt)
    (save-editor-fields)
    (if (null no-tag)
      (set_tile "status_txt" "【提示】图号尚未映射属性标记。")
      (progn
        (setq s-start   (tbp:trim (get_tile "inc_start"))
              s-step    (tbp:trim (get_tile "inc_step"))
              inc-start s-start
              inc-step  s-step
              parsed    (tbp:parse-dwgno s-start)
              step-val  (tbp:parse-int s-step))
        (cond
          ((null parsed)
           (set_tile "status_txt" "【提示】起始图号中未检测到数字，请输入含数字的图号（如 A-01、建施-001）。")
           (mode_tile "inc_start" 2)
          )
          ((null step-val)
           (set_tile "status_txt" "【提示】步长必须为整数（如 1、2、-1）。")
           (mode_tile "inc_step" 2)
          )
          (T
           (setq i 0 cnt 0 new-rows nil)
           (foreach r rows
             (if (>= i start-row)
               (progn
                 (setq gen-no   (tbp:format-dwgno parsed (- i start-row) step-val)
                       new-rows (cons (tbp:row-set-cur r "NO" gen-no) new-rows)
                       cnt      (1+ cnt))
               )
               (setq new-rows (cons r new-rows))
             )
             (setq i (1+ i))
           )
           (setq rows (reverse new-rows))
           (refresh-list)
           (load-editor-fields)
           (set_tile "status_txt"
             (strcat "已对 " (itoa cnt) " 个图框完成图号递增预览（步长 " (itoa step-val)
                     "），确认无误请点击「更新到图框」。"))
          )
        )
      )
    )
  )

  ;; 将所有已变更的属性文本、字高与自动缩字宽因子批量写入图框块，并同步刷新 rows 的 orig 状态
  (defun apply-updates-to-blocks (/ modified-cnt locked-cnt missing-cnt idx row blk
                                    block-updated block-locked block-missing
                                    fld-specs spec fkey ftag fcur forig
                                    eff eff-h eff-w orig-h orig-w need-upd wres
                                    new-rows synced-r fit-note)
    (setvar "CMDECHO" 0)
    (command "_.UNDO" "_Begin")
    (setq undo-started T
          modified-cnt 0
          locked-cnt   0
          missing-cnt  0
          new-rows     nil
          fld-specs    (list (cons "NO"   no-tag)
                             (cons "NAME" name-tag)
                             (cons "PROJ" proj-tag)
                             (cons "SIZE" size-tag)
                             (cons "DATE" date-tag)))

    (princ "\n\n================ 图框更新汇总 ================")
    (setq idx 0)
    (foreach row rows
      (setq blk           (tbp:row-blk row)
            block-updated nil
            block-locked  nil
            block-missing nil
            synced-r      row
            fit-note      "")
      (foreach spec fld-specs
        (setq fkey (car spec)
              ftag (cdr spec))
        (if ftag
          (progn
            (setq fcur  (tbp:row-cur  row fkey)
                  forig (tbp:row-orig row fkey))
            (if (or (= fkey "NAME") (= fkey "PROJ"))
              (progn
                (setq eff    (calc-effective-text-fit row fkey)
                      eff-h  (nth 0 eff)
                      eff-w  (nth 1 eff)
                      orig-h (tbp:row-orig-num row (strcat fkey "_H") 0.0)
                      orig-w (tbp:row-orig-num row (strcat fkey "_W") 1.0)
                      need-upd (or (/= fcur forig)
                                   (and (> eff-h 0.0) (> (abs (- eff-h orig-h)) 1e-3))
                                   (and (> eff-w 0.0) (> (abs (- eff-w orig-w)) 1e-3))))
                (if need-upd
                  (progn
                    (setq wres (tbp:set-attrib-raw blk ftag fcur
                                 (if (> eff-h 0.0) eff-h nil)
                                 (if (> eff-w 0.0) eff-w nil)))
                    (cond
                      ((= wres 'OK)
                       (setq block-updated T
                             synced-r (tbp:row-set-both synced-r fkey fcur))
                       (if (> eff-h 0.0)
                         (setq synced-r (tbp:row-set-both synced-r (strcat fkey "_H") eff-h))
                       )
                       (if (> eff-w 0.0)
                         (setq synced-r (tbp:row-set-both synced-r (strcat fkey "_W") eff-w))
                       )
                       (if (nth 2 eff)
                         (setq fit-note
                           (strcat fit-note " [" (field-label-cn fkey) "缩字:宽"
                                   (tbp:fmt-num eff-w 2) "/高" (tbp:fmt-num eff-h 2) "]"))
                       )
                      )
                      ((= wres 'LOCKED)  (setq block-locked  T))
                      ((= wres 'MISSING) (setq block-missing T))
                    )
                  )
                )
              )
              (if (/= fcur forig)
                (progn
                  (setq wres (tbp:set-attrib-raw blk ftag fcur nil nil))
                  (cond
                    ((= wres 'OK)
                     (setq block-updated T
                           synced-r (tbp:row-set-both synced-r fkey fcur))
                    )
                    ((= wres 'LOCKED)  (setq block-locked  T))
                    ((= wres 'MISSING) (setq block-missing T))
                  )
                )
              )
            )
          )
        )
      )

      (if block-updated
        (progn
          (entupd blk)
          (setq modified-cnt (1+ modified-cnt))
        )
      )
      (if block-locked  (setq locked-cnt  (1+ locked-cnt)))
      (if block-missing (setq missing-cnt (1+ missing-cnt)))
      (setq new-rows (cons synced-r new-rows))

      (princ
        (strcat "\n  #" (tbp:pad-int (1+ idx) 2)
                (cond
                  ((and block-updated (not block-locked) (not block-missing)) " [已更新] ")
                  ((and block-updated (or block-locked block-missing))        " [部分更新] ")
                  (block-locked                                               " [写入失败-图层锁定] ")
                  (block-missing                                              " [跳过-块无对应属性] ")
                  (T                                                          " [未变更] ")
                )
                "图号:" (if no-tag   (tbp:row-cur row "NO")   "-")
                " | 规格:" (if size-tag (tbp:row-cur row "SIZE") "-")
                " | 日期:" (if date-tag (tbp:row-cur row "DATE") "-")
                " | 图名:" (if name-tag (tbp:row-cur row "NAME") "-")
                " | 工程名:" (if proj-tag (tbp:row-cur row "PROJ") "-")
                fit-note))
      (setq idx (1+ idx))
    )

    (setq rows (reverse new-rows))
    (command "_.UNDO" "_End")
    (setq undo-started nil)
    (setvar "CMDECHO" old-cmdecho)

    (princ (strcat "\n=============================================="
                   "\n共成功更新 " (itoa modified-cnt) " / " (itoa total) " 个图框块。"))
    (if (> locked-cnt 0)
      (princ (strcat "\n[注意] 有 " (itoa locked-cnt) " 个图框存在锁定图层属性未能写入，请解锁图层后重试。"))
    )
    (if (> missing-cnt 0)
      (princ (strcat "\n[提示] 有 " (itoa missing-cnt) " 个图框不包含部分已修改的属性标记，已跳过对应属性。"))
    )
    (princ "\n如需撤销属性修改，直接按 Cmd+Z 即可。\n")
    modified-cnt
  )

  ;; 构造当前打印配置的持久化 alist
  (defun build-plot-cfg-alist ()
    (list
      (cons "SAVE"       plt-save)
      (cons "FIXFONT"    plt-fixfont)
      (cons "MODE"       plt-mode)
      (cons "DEV"        plt-dev)
      (cons "AUTO_PAPER" plt-auto-paper)
      (cons "PAPER"      plt-paper)
      (cons "ORIENT"     plt-orient)
      (cons "SCALE_IDX"  plt-scale-idx)
      (cons "SCALE_VAL"  plt-scale-val)
      (cons "CTB"        plt-ctb)
      (cons "LW"         plt-lw)
      (cons "VERBOSE"    plt-verbose)
      (cons "DIR"        plt-dir)
      (cons "NAME_RULE"  plt-name-rule)
      (cons "OVERWRITE"  plt-overwrite)
    )
  )

  ;; 将读取到的持久化配置 alist 应用到当前打印变量
  (defun apply-plot-cfg-alist (cfg / p v)
    (if (and (setq p (assoc "SAVE" cfg)) (member (cdr p) '("0" "1")))
      (setq plt-save (cdr p))
    )
    (if (and (setq p (assoc "FIXFONT" cfg)) (numberp (cdr p)) (>= (cdr p) 0) (<= (cdr p) 2))
      (setq plt-fixfont (cdr p))
    )
    (if (and (setq p (assoc "MODE" cfg)) (numberp (cdr p)) (member (cdr p) '(0 1)))
      (setq plt-mode (cdr p))
    )
    (if (and (setq p (assoc "DEV" cfg)) (= (type (cdr p)) 'STR) (/= (tbp:trim (cdr p)) ""))
      (setq plt-dev (cdr p))
    )
    (if (and (setq p (assoc "AUTO_PAPER" cfg)) (member (cdr p) '("0" "1")))
      (setq plt-auto-paper (cdr p))
    )
    (if (and (setq p (assoc "PAPER" cfg)) (= (type (cdr p)) 'STR) (/= (tbp:trim (cdr p)) ""))
      (setq plt-paper (cdr p))
    )
    (if (and (setq p (assoc "ORIENT" cfg)) (numberp (cdr p)) (>= (cdr p) 0) (<= (cdr p) 2))
      (setq plt-orient (cdr p))
    )
    (if (and (setq p (assoc "SCALE_IDX" cfg)) (numberp (cdr p)) (>= (cdr p) 0) (<= (cdr p) 5))
      (setq plt-scale-idx (cdr p))
    )
    (if (and (setq p (assoc "SCALE_VAL" cfg)) (= (type (cdr p)) 'STR) (/= (tbp:trim (cdr p)) ""))
      (setq plt-scale-val (cdr p))
    )
    (if (and (setq p (assoc "CTB" cfg)) (= (type (cdr p)) 'STR))
      (setq plt-ctb (cdr p))
    )
    (if (and (setq p (assoc "LW" cfg)) (member (cdr p) '("0" "1")))
      (setq plt-lw (cdr p))
    )
    (if (and (setq p (assoc "VERBOSE" cfg)) (member (cdr p) '("0" "1")))
      (setq plt-verbose (cdr p))
    )
    (if (and (setq p (assoc "DIR" cfg)) (= (type (cdr p)) 'STR) (/= (tbp:trim (cdr p)) ""))
      (setq plt-dir (cdr p))
    )
    (if (and (setq p (assoc "NAME_RULE" cfg)) (numberp (cdr p)) (>= (cdr p) 0) (<= (cdr p) 3))
      (setq plt-name-rule (cdr p))
    )
    (if (and (setq p (assoc "OVERWRITE" cfg)) (member (cdr p) '("0" "1")))
      (setq plt-overwrite (cdr p))
    )
  )

  ;; 从打印面板实时同步全部下拉开关与输入框状态（仅在 start_dialog 后调用）
  (defun sync-plot-vars-from-ui (/ v)
    (if (setq v (read-onfirst-popup "pop_plt_save"))       (setq plt-save v))
    (if (setq v (read-onfirst-popup "pop_plt_auto_paper")) (setq plt-auto-paper v))
    (if (setq v (read-onfirst-popup "pop_plt_lw"))         (setq plt-lw v))
    (if (setq v (read-onfirst-popup "pop_plt_verbose"))    (setq plt-verbose v))
    (if (setq v (read-onfirst-popup "pop_plt_overwrite"))  (setq plt-overwrite v))
    (if (and (setq v (get_tile "pop_plt_fixfont"))   (/= v "")) (setq plt-fixfont (atoi v)))
    (if (and (setq v (get_tile "pop_plt_scope"))     (/= v "")) (setq plt-scope (atoi v)))
    (if (and (setq v (get_tile "pop_plt_mode"))      (/= v "")) (setq plt-mode (atoi v)))
    (if (and (setq v (get_tile "pop_plt_orient"))    (/= v "")) (setq plt-orient (atoi v)))
    (if (and (setq v (get_tile "pop_plt_scale"))     (/= v "")) (setq plt-scale-idx (atoi v)))
    (if (and (setq v (get_tile "pop_plt_name_rule")) (/= v "")) (setq plt-name-rule (atoi v)))
    (setq plt-dev       (tbp:trim (get_tile "edit_plt_dev"))
          plt-paper     (tbp:trim (get_tile "edit_plt_paper"))
          plt-scale-val (tbp:trim (get_tile "edit_plt_scale"))
          plt-ctb       (tbp:trim (get_tile "edit_plt_ctb"))
          plt-dir       (tbp:trim (get_tile "edit_plt_dir")))
  )

  ;; 将当前 plt-* 变量填充/刷新到打印面板全部控件（首次打开与按上次设置载入共用）
  (defun apply-plot-vars-to-ui (/ dev-idx paper-idx ctb-idx)
    (init-onfirst-popup "pop_plt_save" "√ 是(先更新属性和字号)" "× 否(仅按图面打印)" plt-save)

    (start_list "pop_plt_fixfont" 3)
    (add_list "保留CAD原字体(仅设PDFSHX=0)")
    (add_list "仅修复缺失字体(同风格匹配)")
    (add_list "强制转SHX矢量(乱码兜底)")
    (end_list)
    (set_tile "pop_plt_fixfont" (itoa plt-fixfont))

    (start_list "pop_plt_scope" 3)
    (add_list (strcat "全部图框 (共 " (itoa total) " 张)"))
    (add_list (strcat "仅当前选中图框 (第 " (itoa (1+ cur-idx)) " 张 - 试打验证)"))
    (add_list "指定起止序号")
    (end_list)
    (set_tile "pop_plt_scope" (itoa plt-scope))
    (set_tile "edit_plt_from" (itoa plt-from))
    (set_tile "edit_plt_to"   (itoa plt-to))

    (start_list "pop_plt_mode" 3)
    (add_list "导出 PDF 文件")
    (add_list "直接发送到打印机")
    (end_list)
    (set_tile "pop_plt_mode" (itoa plt-mode))

    (start_list "pop_plt_dev_pre" 3)
    (foreach it *TBP-PLT-DEV-PRESETS* (add_list it))
    (end_list)
    (setq dev-idx (tbp:index-of-str *TBP-PLT-DEV-PRESETS* plt-dev (1- (length *TBP-PLT-DEV-PRESETS*))))
    (set_tile "pop_plt_dev_pre" (itoa dev-idx))
    (set_tile "edit_plt_dev" plt-dev)

    (init-onfirst-popup "pop_plt_auto_paper" "√ 是(按A0~A4自动匹配)" "× 否(统一默认纸张)" plt-auto-paper)
    (start_list "pop_plt_paper_pre" 3)
    (foreach it *TBP-PLT-PAPER-PRESETS* (add_list it))
    (end_list)
    (setq paper-idx (tbp:index-of-str *TBP-PLT-PAPER-PRESETS* plt-paper (1- (length *TBP-PLT-PAPER-PRESETS*))))
    (set_tile "pop_plt_paper_pre" (itoa paper-idx))
    (set_tile "edit_plt_paper" plt-paper)

    (start_list "pop_plt_orient" 3)
    (add_list "自动(按图框宽高比)")
    (add_list "横向(Landscape)")
    (add_list "纵向(Portrait)")
    (end_list)
    (set_tile "pop_plt_orient" (itoa plt-orient))

    (start_list "pop_plt_scale" 3)
    (foreach it *TBP-PLT-SCALE-PRESETS* (add_list it))
    (end_list)
    (set_tile "pop_plt_scale" (itoa plt-scale-idx))
    (set_tile "edit_plt_scale" plt-scale-val)

    (start_list "pop_plt_ctb_pre" 3)
    (foreach it *TBP-PLT-CTB-PRESETS* (add_list it))
    (end_list)
    (setq ctb-idx (tbp:index-of-str *TBP-PLT-CTB-PRESETS* plt-ctb (1- (length *TBP-PLT-CTB-PRESETS*))))
    (set_tile "pop_plt_ctb_pre" (itoa ctb-idx))
    (set_tile "edit_plt_ctb" plt-ctb)
    (init-onfirst-popup "pop_plt_lw"      "√ 是" "× 否" plt-lw)
    (init-onfirst-popup "pop_plt_verbose" "√ 是" "× 否" plt-verbose)

    (set_tile "edit_plt_dir" plt-dir)
    (start_list "pop_plt_name_rule" 3)
    (add_list "序号_图号_图名.pdf")
    (add_list "图号_图名.pdf")
    (add_list "图号.pdf")
    (add_list "图名.pdf")
    (end_list)
    (set_tile "pop_plt_name_rule" (itoa plt-name-rule))
    (init-onfirst-popup "pop_plt_overwrite" "√ 是(同批防重名)" "× 否(自动加后缀)" plt-overwrite)
  )

  ;; 同步批量打印子面板控件启用状态
  (defun sync-plot-enable-states (/ dis-range dis-scale dis-pdf)
    (setq dis-range (if (= plt-scope 2) 0 1)
          dis-scale (if (= plt-scale-idx 5) 0 1)
          dis-pdf   (if (= plt-mode 0) 0 1))
    (mode_tile "edit_plt_from"     dis-range)
    (mode_tile "edit_plt_to"       dis-range)
    (mode_tile "edit_plt_scale"    dis-scale)
    (mode_tile "pop_plt_fixfont"   dis-pdf)
    (mode_tile "edit_plt_dir"      dis-pdf)
    (mode_tile "pop_plt_name_rule" dis-pdf)
    (mode_tile "pop_plt_overwrite" dis-pdf)
  )

  ;; 实时预览本批图框的待打印张数与图纸规格匹配情况
  ;; do-sync = nil 时（start_dialog 之前）不调用 get_tile，避免覆盖默认开关值
  (defun update-plot-status-preview (do-sync / idxs i v-from v-to c0 c1 c2 c3 c4 c-unk code r summary cnt-pfx)
    (if do-sync (sync-plot-vars-from-ui))
    (setq idxs nil)
    (cond
      ((= plt-scope 1) (setq idxs (list cur-idx)))
      ((= plt-scope 2)
       (setq v-from (if do-sync (tbp:parse-int (get_tile "edit_plt_from")) plt-from)
             v-to   (if do-sync (tbp:parse-int (get_tile "edit_plt_to"))   plt-to))
       (if (and v-from v-to (>= v-from 1) (<= v-to total) (<= v-from v-to))
         (progn
           (setq i (1- v-from))
           (while (< i v-to) (setq idxs (cons i idxs) i (1+ i)))
           (setq idxs (reverse idxs))
         )
       )
      )
      (T
       (setq i 0)
       (while (< i total) (setq idxs (cons i idxs) i (1+ i)))
       (setq idxs (reverse idxs))
      )
    )
    (setq cnt-pfx (strcat "本次待打印 " (itoa (length idxs)) " 张 | "))
    (if (/= plt-auto-paper "1")
      (set_tile "plt_status"
        (strcat cnt-pfx "全部统一使用默认纸张「" plt-paper "」。"))
      (if (null size-tag)
        (set_tile "plt_status"
          (strcat cnt-pfx "【注意】主面板未映射「图纸规格」属性，将全部回退使用默认纸张！"))
        (progn
          (setq c0 0 c1 0 c2 0 c3 0 c4 0 c-unk 0)
          (foreach i idxs
            (setq r (nth i rows)
                  code (tbp:size-code-from-str (tbp:row-cur r "SIZE")))
            (cond
              ((= code "A0") (setq c0 (1+ c0)))
              ((= code "A1") (setq c1 (1+ c1)))
              ((= code "A2") (setq c2 (1+ c2)))
              ((= code "A3") (setq c3 (1+ c3)))
              ((= code "A4") (setq c4 (1+ c4)))
              (T             (setq c-unk (1+ c-unk)))
            )
          )
          (setq summary "")
          (if (> c0 0) (setq summary (strcat summary " A0x" (itoa c0))))
          (if (> c1 0) (setq summary (strcat summary " A1x" (itoa c1))))
          (if (> c2 0) (setq summary (strcat summary " A2x" (itoa c2))))
          (if (> c3 0) (setq summary (strcat summary " A3x" (itoa c3))))
          (if (> c4 0) (setq summary (strcat summary " A4x" (itoa c4))))
          (if (= summary "")
            (set_tile "plt_status"
              (strcat cnt-pfx "【注意】未识别到 A0~A4 规格，将全部回退使用默认纸张！"))
            (set_tile "plt_status"
              (strcat cnt-pfx "规格匹配:" summary
                      (if (> c-unk 0) (strcat " | 未识别回退默认x" (itoa c-unk)) " | 全部已匹配")))
          )
        )
      )
    )
  )

  ;; 运行「批量打印」子面板，返回 1 表示开始打印，0 表示返回主面板
  (defun run-plot-dialog (/ dirty-cnt res v-from v-to saved-p loaded-cfg)
    (if (not (new_dialog "tb_plot_panel" dcl-id))
      (progn
        (princ "\n[错误] 无法初始化批量打印面板。")
        0
      )
      (progn
        (setq dirty-cnt (count-dirty-rows))
        (set_tile "plt_info"
          (strcat "共获取 " (itoa total) " 张图框（当前选中第 " (itoa (1+ cur-idx))
                  " 张） | 待保存修改: " (itoa dirty-cnt) " 张"
                  " | 当前空间: " (if (= (getvar "TILEMODE") 1) "模型空间" (strcat "布局 " (getvar "CTAB")))))

        (apply-plot-vars-to-ui)
        (sync-plot-enable-states)
        ;; start_dialog 之前传 nil，绝不调用 get_tile 覆盖已初始化的默认值
        (update-plot-status-preview nil)

        ;; ---- 子面板事件绑定 ----
        (action_tile "pop_plt_save"    "(setq plt-save (read-onfirst-popup \"pop_plt_save\"))")
        (action_tile "pop_plt_fixfont" "(setq plt-fixfont (atoi $value))")
        (action_tile "pop_plt_scope"
          "(progn
             (setq plt-scope (atoi $value))
             (sync-plot-enable-states)
             (update-plot-status-preview T)
           )"
        )
        (action_tile "edit_plt_from" "(update-plot-status-preview T)")
        (action_tile "edit_plt_to"   "(update-plot-status-preview T)")
        (action_tile "pop_plt_mode"
          "(progn
             (setq plt-mode (atoi $value))
             (sync-plot-enable-states)
           )"
        )
        (action_tile "pop_plt_dev_pre"
          "(if (< (atoi $value) (1- (length *TBP-PLT-DEV-PRESETS*)))
             (progn
               (setq plt-dev (nth (atoi $value) *TBP-PLT-DEV-PRESETS*))
               (set_tile \"edit_plt_dev\" plt-dev)
             )
           )"
        )
        (action_tile "pop_plt_auto_paper"
          "(progn
             (setq plt-auto-paper (read-onfirst-popup \"pop_plt_auto_paper\"))
             (update-plot-status-preview T)
           )"
        )
        (action_tile "pop_plt_paper_pre"
          "(if (< (atoi $value) (1- (length *TBP-PLT-PAPER-PRESETS*)))
             (progn
               (setq plt-paper (nth (atoi $value) *TBP-PLT-PAPER-PRESETS*))
               (set_tile \"edit_plt_paper\" plt-paper)
               (update-plot-status-preview T)
             )
           )"
        )
        (action_tile "edit_plt_paper" "(update-plot-status-preview T)")
        (action_tile "pop_plt_orient" "(setq plt-orient (atoi $value))")
        (action_tile "pop_plt_scale"
          "(progn
             (setq plt-scale-idx (atoi $value))
             (cond
               ((= plt-scale-idx 0) (setq plt-scale-val \"F\"))
               ((< plt-scale-idx 5) (setq plt-scale-val (nth plt-scale-idx *TBP-PLT-SCALE-PRESETS*)))
             )
             (set_tile \"edit_plt_scale\" plt-scale-val)
             (sync-plot-enable-states)
           )"
        )
        (action_tile "pop_plt_ctb_pre"
          "(cond
             ((= (atoi $value) 2)
              (setq plt-ctb \".\")
              (set_tile \"edit_plt_ctb\" \".\"))
             ((< (atoi $value) 2)
              (setq plt-ctb (nth (atoi $value) *TBP-PLT-CTB-PRESETS*))
              (set_tile \"edit_plt_ctb\" plt-ctb))
           )"
        )
        (action_tile "pop_plt_lw"        "(setq plt-lw (read-onfirst-popup \"pop_plt_lw\"))")
        (action_tile "pop_plt_verbose"   "(setq plt-verbose (read-onfirst-popup \"pop_plt_verbose\"))")
        (action_tile "pop_plt_name_rule" "(setq plt-name-rule (atoi $value))")
        (action_tile "pop_plt_overwrite" "(setq plt-overwrite (read-onfirst-popup \"pop_plt_overwrite\"))")

        ;; 保存当前打印设置到磁盘配置文件
        (action_tile "btn_plt_save_cfg"
          "(progn
             (sync-plot-vars-from-ui)
             (setq saved-p (tbp:save-plot-cfg (build-plot-cfg-alist)))
             (if saved-p
               (set_tile \"plt_status\" \"已保存当前打印设置，下次可点「按上次打印设置」一键载入。\")
               (set_tile \"plt_status\" \"【错误】保存打印设置文件失败，请检查目录写权限。\")
             )
           )"
        )

        ;; 按上次保存的打印设置一键载入全部参数
        (action_tile "btn_plt_load_cfg"
          "(progn
             (setq loaded-cfg (tbp:load-plot-cfg))
             (if loaded-cfg
               (progn
                 (apply-plot-cfg-alist loaded-cfg)
                 (apply-plot-vars-to-ui)
                 (sync-plot-enable-states)
                 (update-plot-status-preview nil)
                 (set_tile \"plt_status\" \"已按上次保存的打印设置载入全部参数。\")
               )
               (set_tile \"plt_status\" \"【提示】未找到已保存的打印设置，请先调整参数后点击「保存打印设置」。\")
             )
           )"
        )

        (action_tile "btn_plt_run"
          "(progn
             (sync-plot-vars-from-ui)
             (setq v-from (tbp:parse-int (get_tile \"edit_plt_from\"))
                   v-to   (tbp:parse-int (get_tile \"edit_plt_to\")))
             (cond
               ((and (= plt-save \"1\") (find-dup-tag))
                (set_tile \"plt_status\"
                  (strcat \"【无法打印】主面板存在重复属性标记「\" (find-dup-tag) \"」，请先返回修正或关闭打印前更新！\"))
               )
               ((= plt-dev \"\")
                (set_tile \"plt_status\" \"【提示】请输入有效的输出设备名称（如 AutoCAD PDF (High Quality Print).pc3）。\")
                (mode_tile \"edit_plt_dev\" 2)
               )
               ((= plt-paper \"\")
                (set_tile \"plt_status\" \"【提示】请输入默认纸张名称。\")
                (mode_tile \"edit_plt_paper\" 2)
               )
               ((and (= plt-mode 0) (= plt-dir \"\"))
                (set_tile \"plt_status\" \"【提示】请输入 PDF 输出目录路径。\")
                (mode_tile \"edit_plt_dir\" 2)
               )
               ((and (= plt-scope 2)
                     (or (null v-from) (null v-to) (< v-from 1) (> v-to total) (> v-from v-to)))
                (set_tile \"plt_status\"
                  (strcat \"【提示】起止序号无效，请输入 1 ~ \" (itoa total) \" 且起始 <= 结束。\"))
                (mode_tile \"edit_plt_from\" 2)
               )
               (T
                (if (= plt-scope 2)
                  (setq plt-from v-from plt-to v-to)
                )
                ;; 打印启动时同步记录为最近一次打印设置，方便下次点「按上次打印设置」直接复现
                (tbp:save-plot-cfg (build-plot-cfg-alist))
                (done_dialog 1)
               )
             )
           )"
        )
        (action_tile "btn_plt_back"
          "(progn
             (sync-plot-vars-from-ui)
             (done_dialog 0)
           )"
        )

        (setq res (start_dialog))
        ;; 保存会话记忆参数
        (setq *TBP-PLT-SAVE*       plt-save
              *TBP-PLT-FIXFONT*    plt-fixfont
              *TBP-PLT-SCOPE*      plt-scope
              *TBP-PLT-MODE*       plt-mode
              *TBP-PLT-DEV*        plt-dev
              *TBP-PLT-AUTO-PAPER* plt-auto-paper
              *TBP-PLT-PAPER*      plt-paper
              *TBP-PLT-ORIENT*     plt-orient
              *TBP-PLT-SCALE-IDX*  plt-scale-idx
              *TBP-PLT-SCALE-VAL*  plt-scale-val
              *TBP-PLT-CTB*        plt-ctb
              *TBP-PLT-LW*         plt-lw
              *TBP-PLT-VERBOSE*    plt-verbose
              *TBP-PLT-DIR*        plt-dir
              *TBP-PLT-NAME-RULE*  plt-name-rule
              *TBP-PLT-OVERWRITE*  plt-overwrite)
        res
      )
    )
  )

  ;; -------------------- 主流程开始 --------------------
  (setq old-cmdecho    (getvar "CMDECHO")
        undo-started   nil
        zoomed-p       nil
        pdf-font-state nil
        dcl-id         -1)

  (princ "\n=== 图框属性批量修改与打印面板 (macOS) ===")

  ;; 第 1 步：批量获取图框块
  (setq blk-list (tbp:select-blocks))
  (if (or (null blk-list) (= (setq total (length blk-list)) 0))
    (progn
      (princ "\n未获取到带属性的图框块，命令结束。")
      (princ)
    )
    (progn
      ;; 第 2 步：收集属性标记并自动匹配默认【图号/图名/工程名/图纸规格/日期】标记
      (setq all-tags (tbp:collect-all-tags blk-list))
      (if (null all-tags)
        (princ "\n所选图框块中未检测到任何属性 (ATTRIB)。")
        (progn
          (setq popup-items (cons "(不修改)" all-tags)
                used-idxs   nil)

          (setq no-pop-idx (tbp:find-tag-popup-idx all-tags *TBP-NO-TAGS* used-idxs))
          (if (> no-pop-idx 0) (setq used-idxs (cons no-pop-idx used-idxs)))

          (setq name-pop-idx (tbp:find-tag-popup-idx all-tags *TBP-NAME-TAGS* used-idxs))
          (if (> name-pop-idx 0) (setq used-idxs (cons name-pop-idx used-idxs)))

          (setq proj-pop-idx (tbp:find-tag-popup-idx all-tags *TBP-PROJ-TAGS* used-idxs))
          (if (> proj-pop-idx 0) (setq used-idxs (cons proj-pop-idx used-idxs)))

          (setq size-pop-idx (tbp:find-tag-popup-idx all-tags *TBP-SIZE-TAGS* used-idxs))
          (if (> size-pop-idx 0) (setq used-idxs (cons size-pop-idx used-idxs)))

          (setq date-pop-idx (tbp:find-tag-popup-idx all-tags *TBP-DATE-TAGS* used-idxs))
          (if (> date-pop-idx 0) (setq used-idxs (cons date-pop-idx used-idxs)))

          (if (and (= no-pop-idx 0) (>= (length all-tags) 1))
            (progn
              (setq no-pop-idx 1)
              (while (and (<= no-pop-idx (length all-tags)) (member no-pop-idx used-idxs))
                (setq no-pop-idx (1+ no-pop-idx))
              )
              (if (> no-pop-idx (length all-tags))
                (setq no-pop-idx 0)
                (setq used-idxs (cons no-pop-idx used-idxs))
              )
            )
          )
          (if (and (= name-pop-idx 0) (>= (length all-tags) 2))
            (progn
              (setq name-pop-idx 1)
              (while (and (<= name-pop-idx (length all-tags)) (member name-pop-idx used-idxs))
                (setq name-pop-idx (1+ name-pop-idx))
              )
              (if (> name-pop-idx (length all-tags))
                (setq name-pop-idx 0)
                (setq used-idxs (cons name-pop-idx used-idxs))
              )
            )
          )

          (setq no-tag   (if (> no-pop-idx 0)   (nth no-pop-idx popup-items)   nil)
                name-tag (if (> name-pop-idx 0) (nth name-pop-idx popup-items) nil)
                proj-tag (if (> proj-pop-idx 0) (nth proj-pop-idx popup-items) nil)
                size-tag (if (> size-pop-idx 0) (nth size-pop-idx popup-items) nil)
                date-tag (if (> date-pop-idx 0) (nth date-pop-idx popup-items) nil)
                name-fit-on    *TBP-SESS-NAME-FIT*
                name-norm-maxw *TBP-SESS-NAME-MAXW*
                proj-fit-on    *TBP-SESS-PROJ-FIT*
                proj-norm-maxw *TBP-SESS-PROJ-MAXW*
                rows     (rebuild-rows)
                cur-idx  0
                inc-step "1")

          ;; 初始化批量打印会话默认值（每次进入 GTBP 打印范围均默认「全部图框」，避免误沿用试打 1 张）
          (setq plt-save       *TBP-PLT-SAVE*
                plt-fixfont    *TBP-PLT-FIXFONT*
                plt-scope      0
                plt-from       1
                plt-to         total
                plt-mode       *TBP-PLT-MODE*
                plt-dev        *TBP-PLT-DEV*
                plt-auto-paper *TBP-PLT-AUTO-PAPER*
                plt-paper      *TBP-PLT-PAPER*
                plt-orient     *TBP-PLT-ORIENT*
                plt-scale-idx  *TBP-PLT-SCALE-IDX*
                plt-scale-val  *TBP-PLT-SCALE-VAL*
                plt-ctb        *TBP-PLT-CTB*
                plt-lw         *TBP-PLT-LW*
                plt-verbose    *TBP-PLT-VERBOSE*
                plt-dir        (if (and *TBP-PLT-DIR* (/= (tbp:trim *TBP-PLT-DIR*) ""))
                                 *TBP-PLT-DIR*
                                 (tbp:default-pdf-dir))
                plt-name-rule  *TBP-PLT-NAME-RULE*
                plt-overwrite  *TBP-PLT-OVERWRITE*)

          ;; 初始化起始图号输入框
          (setq inc-start (if no-tag (tbp:trim (tbp:row-cur (car rows) "NO")) ""))
          (if (or (= inc-start "") (null (tbp:parse-dwgno inc-start)))
            (setq inc-start "A-01")
          )

          ;; 第 3 步：加载面板 DCL
          (setq dcl-id (tbp:load-panel-dcl))
          (if (< dcl-id 0)
            (princ "\n[错误] 无法加载面板 DCL 文件。")
            (progn
              ;; 面板循环状态码:
              ;;   2 = 定位查看后返回
              ;;   3 = 图上量取【图名】格宽后返回
              ;;   4 = 图上量取【工程名】格宽后返回
              ;;   5 = 打开【批量打印】子面板（取消则返回主面板，确认则转入打印 6）
              ;;   1 = 更新到图框并退出
              ;;   6 = 执行批量打印并退出
              ;;   0 = 取消退出
              (setq dlg-status 2)
              (while (member dlg-status '(2 3 4 5))
                (if (not (new_dialog "tb_panel" dcl-id))
                  (progn
                    (princ "\n[错误] 初始化面板失败。")
                    (setq dlg-status 0)
                  )
                  (progn
                    ;; 填充 5 个属性标记下拉列表
                    (foreach pair (list (cons "pop_no"   no-pop-idx)
                                        (cons "pop_name" name-pop-idx)
                                        (cons "pop_proj" proj-pop-idx)
                                        (cons "pop_size" size-pop-idx)
                                        (cons "pop_date" date-pop-idx))
                      (start_list (car pair) 3)
                      (foreach it popup-items (add_list it))
                      (end_list)
                      (set_tile (car pair) (itoa (cdr pair)))
                    )

                    ;; 填充常用图纸规格快捷下拉列表
                    (start_list "pop_size_pre" 3)
                    (foreach it *TBP-SIZE-PRESETS* (add_list it))
                    (end_list)
                    (set_tile "pop_size_pre" "0")

                    ;; 填充图名/工程名超框自动缩字下拉开关
                    (init-yn-popup "pop_name_fit" "× 关闭" "√ 开启" name-fit-on)
                    (init-yn-popup "pop_proj_fit" "× 关闭" "√ 开启" proj-fit-on)

                    ;; 填充图框列表与编辑区域
                    (refresh-list)
                    (load-editor-fields)
                    (set_tile "inc_start" inc-start)
                    (set_tile "inc_step"  inc-step)
                    (sync-enable-states)

                    ;; ---- 绑定属性映射下拉框事件 ----
                    (action_tile "pop_no"
                      "(progn
                         (save-editor-fields)
                         (setq no-pop-idx (atoi $value)
                               no-tag (if (> no-pop-idx 0) (nth no-pop-idx popup-items) nil))
                         (reload-field-from-blocks \"NO\")
                         (if (and no-tag (tbp:parse-dwgno (tbp:trim (tbp:row-cur (car rows) \"NO\"))))
                           (progn
                             (setq inc-start (tbp:trim (tbp:row-cur (car rows) \"NO\")))
                             (set_tile \"inc_start\" inc-start)
                           )
                         )
                         (refresh-list)
                         (load-editor-fields)
                         (sync-enable-states)
                       )"
                    )

                    (action_tile "pop_name"
                      "(progn
                         (save-editor-fields)
                         (setq name-pop-idx (atoi $value)
                               name-tag (if (> name-pop-idx 0) (nth name-pop-idx popup-items) nil))
                         (reload-field-from-blocks \"NAME\")
                         (refresh-list)
                         (load-editor-fields)
                         (sync-enable-states)
                       )"
                    )

                    (action_tile "pop_proj"
                      "(progn
                         (save-editor-fields)
                         (setq proj-pop-idx (atoi $value)
                               proj-tag (if (> proj-pop-idx 0) (nth proj-pop-idx popup-items) nil))
                         (reload-field-from-blocks \"PROJ\")
                         (refresh-list)
                         (load-editor-fields)
                         (sync-enable-states)
                       )"
                    )

                    (action_tile "pop_size"
                      "(progn
                         (save-editor-fields)
                         (setq size-pop-idx (atoi $value)
                               size-tag (if (> size-pop-idx 0) (nth size-pop-idx popup-items) nil))
                         (reload-field-from-blocks \"SIZE\")
                         (refresh-list)
                         (load-editor-fields)
                         (sync-enable-states)
                       )"
                    )

                    (action_tile "pop_date"
                      "(progn
                         (save-editor-fields)
                         (setq date-pop-idx (atoi $value)
                               date-tag (if (> date-pop-idx 0) (nth date-pop-idx popup-items) nil))
                         (reload-field-from-blocks \"DATE\")
                         (refresh-list)
                         (load-editor-fields)
                         (sync-enable-states)
                       )"
                    )

                    ;; ---- 绑定图框列表事件 ----
                    (action_tile "blk_list"
                      "(if (and $value (/= $value \"\"))
                         (progn
                           (save-editor-fields)
                           (setq cur-idx (atoi $value))
                           (load-editor-fields)
                           (if (= $reason 4) (focus-first-enabled-edit))
                         )
                       )"
                    )

                    ;; ---- 绑定编辑框与字高事件 ----
                    (action_tile "edit_no"
                      "(progn
                         (save-editor-fields)
                         (if (and (= $reason 1) name-tag)
                           (mode_tile \"edit_name\" 2)
                         )
                       )"
                    )

                    (action_tile "edit_name"
                      "(progn
                         (save-editor-fields)
                         (if (= $reason 1)
                           (if (< cur-idx (1- total))
                             (progn
                               (setq cur-idx (1+ cur-idx))
                               (set_tile \"blk_list\" (itoa cur-idx))
                               (load-editor-fields)
                               (mode_tile \"edit_name\" 2)
                             )
                             (progn
                               (load-editor-fields)
                               (set_tile \"status_txt\" \"已编辑到最后一张图框，点击「更新到图框」或「批量打印」。\")
                             )
                           )
                           (load-editor-fields)
                         )
                       )"
                    )

                    (action_tile "edit_name_h" "(progn (save-editor-fields) (load-editor-fields))")
                    (action_tile "btn_name_h_all" "(apply-height-all \"NAME\")")

                    (action_tile "edit_proj"   "(progn (save-editor-fields) (load-editor-fields))")
                    (action_tile "edit_proj_h" "(progn (save-editor-fields) (load-editor-fields))")
                    (action_tile "btn_proj_h_all" "(apply-height-all \"PROJ\")")

                    (action_tile "edit_size"   "(save-editor-fields)")
                    (action_tile "edit_date"   "(save-editor-fields)")

                    ;; ---- 超框自动缩字开关、格宽输入与图上量取 ----
                    (action_tile "pop_name_fit"
                      "(progn
                         (setq name-fit-on (get_tile \"pop_name_fit\")
                               *TBP-SESS-NAME-FIT* name-fit-on)
                         (save-editor-fields)
                         (sync-enable-states)
                         (refresh-list)
                         (load-editor-fields)
                         (if (and (= name-fit-on \"1\") (<= name-norm-maxw 0.0))
                           (progn
                             (set_tile \"status_txt\" \"【提示】请输入图名「格宽」或点击「图上量取」以启用图名超框自动缩字。\")
                             (mode_tile \"edit_name_maxw\" 2)
                           )
                         )
                       )"
                    )
                    (action_tile "edit_name_maxw"
                      "(progn
                         (save-editor-fields)
                         (if (and (> name-norm-maxw 0.0) (= name-fit-on \"0\"))
                           (setq name-fit-on \"1\" *TBP-SESS-NAME-FIT* \"1\")
                         )
                         (sync-enable-states)
                         (refresh-list)
                         (load-editor-fields)
                       )"
                    )
                    (action_tile "btn_meas_name_w"
                      "(progn
                         (save-editor-fields)
                         (setq inc-start (get_tile \"inc_start\")
                               inc-step  (get_tile \"inc_step\"))
                         (done_dialog 3)
                       )"
                    )

                    (action_tile "pop_proj_fit"
                      "(progn
                         (setq proj-fit-on (get_tile \"pop_proj_fit\")
                               *TBP-SESS-PROJ-FIT* proj-fit-on)
                         (save-editor-fields)
                         (sync-enable-states)
                         (refresh-list)
                         (load-editor-fields)
                         (if (and (= proj-fit-on \"1\") (<= proj-norm-maxw 0.0))
                           (progn
                             (set_tile \"status_txt\" \"【提示】请输入工程名「格宽」或点击「图上量取」以启用工程名超框自动缩字。\")
                             (mode_tile \"edit_proj_maxw\" 2)
                           )
                         )
                       )"
                    )
                    (action_tile "edit_proj_maxw"
                      "(progn
                         (save-editor-fields)
                         (if (and (> proj-norm-maxw 0.0) (= proj-fit-on \"0\"))
                           (setq proj-fit-on \"1\" *TBP-SESS-PROJ-FIT* \"1\")
                         )
                         (sync-enable-states)
                         (refresh-list)
                         (load-editor-fields)
                       )"
                    )
                    (action_tile "btn_meas_proj_w"
                      "(progn
                         (save-editor-fields)
                         (setq inc-start (get_tile \"inc_start\")
                               inc-step  (get_tile \"inc_step\"))
                         (done_dialog 4)
                       )"
                    )

                    ;; 图纸规格快捷下拉
                    (action_tile "pop_size_pre"
                      "(if (and $value (> (atoi $value) 0))
                         (progn
                           (set_tile \"edit_size\" (nth (atoi $value) *TBP-SIZE-PRESETS*))
                           (set_tile \"pop_size_pre\" \"0\")
                           (save-editor-fields)
                           (set_tile \"status_txt\" \"已填入所选图纸规格，可点击右侧「全部应用」同步到全部图框。\")
                         )
                       )"
                    )

                    ;; 日期快捷填入当前年月 (YYYY.MM)
                    (action_tile "btn_date_now"
                      "(progn
                         (set_tile \"edit_date\" (tbp:today-ym))
                         (save-editor-fields)
                         (set_tile \"status_txt\" (strcat \"已填入本月日期「\" (tbp:today-ym) \"」，可点击右侧「全部应用」同步到全部图框。\"))
                       )"
                    )

                    ;; 方式 A：工程名 / 图纸规格 / 日期一键批量应用
                    (action_tile "btn_proj_all"  "(apply-field-batch \"PROJ\" 0)")
                    (action_tile "btn_proj_from" "(apply-field-batch \"PROJ\" cur-idx)")
                    (action_tile "btn_size_all"  "(apply-field-batch \"SIZE\" 0)")
                    (action_tile "btn_size_from" "(apply-field-batch \"SIZE\" cur-idx)")
                    (action_tile "btn_date_all"  "(apply-field-batch \"DATE\" 0)")
                    (action_tile "btn_date_from" "(apply-field-batch \"DATE\" cur-idx)")

                    ;; ---- 上一张 / 下一张 ----
                    (action_tile "btn_prev"
                      "(progn
                         (save-editor-fields)
                         (if (> cur-idx 0)
                           (progn
                             (setq cur-idx (1- cur-idx))
                             (set_tile \"blk_list\" (itoa cur-idx))
                             (load-editor-fields)
                           )
                         )
                       )"
                    )
                    (action_tile "btn_next"
                      "(progn
                         (save-editor-fields)
                         (if (< cur-idx (1- total))
                           (progn
                             (setq cur-idx (1+ cur-idx))
                             (set_tile \"blk_list\" (itoa cur-idx))
                             (load-editor-fields)
                           )
                         )
                       )"
                    )

                    ;; ---- 上移 / 下移调整顺序 ----
                    (action_tile "btn_up"
                      "(progn
                         (save-editor-fields)
                         (if (> cur-idx 0)
                           (progn
                             (setq rows (tbp:swap-nth rows cur-idx (1- cur-idx))
                                   cur-idx (1- cur-idx))
                             (refresh-list)
                             (load-editor-fields)
                           )
                         )
                       )"
                    )
                    (action_tile "btn_down"
                      "(progn
                         (save-editor-fields)
                         (if (< cur-idx (1- total))
                           (progn
                             (setq rows (tbp:swap-nth rows cur-idx (1+ cur-idx))
                                   cur-idx (1+ cur-idx))
                             (refresh-list)
                             (load-editor-fields)
                           )
                         )
                       )"
                    )

                    ;; ---- 定位查看当前图框 ----
                    (action_tile "btn_zoom"
                      "(progn
                         (save-editor-fields)
                         (setq inc-start (get_tile \"inc_start\")
                               inc-step  (get_tile \"inc_step\"))
                         (done_dialog 2)
                       )"
                    )

                    ;; ---- 还原当前行 / 还原全部 ----
                    (action_tile "btn_reset_cur"
                      "(progn
                         (setq rows (tbp:replace-nth rows cur-idx (tbp:row-reset (nth cur-idx rows))))
                         (refresh-list)
                         (load-editor-fields)
                         (set_tile \"status_txt\" (strcat \"已还原第 \" (itoa (1+ cur-idx)) \" 张图框的文字与字号修改。\"))
                       )"
                    )
                    (action_tile "btn_reset"
                      "(progn
                         (setq rows (mapcar 'tbp:row-reset rows))
                         (refresh-list)
                         (load-editor-fields)
                         (set_tile \"status_txt\" \"已还原全部图框的文字与字号修改。\")
                       )"
                    )

                    ;; ---- 图号递增按钮 ----
                    (action_tile "btn_inc_all"  "(do-increment 0)")
                    (action_tile "btn_inc_from" "(do-increment cur-idx)")

                    ;; ---- 确认更新 / 批量打印 / 取消 ----
                    (action_tile "btn_ok"
                      "(progn
                         (save-editor-fields)
                         (cond
                           ((find-dup-tag)
                            (set_tile \"status_txt\"
                              (strcat \"【无法保存】属性标记「\" (find-dup-tag) \"」被重复映射，请先修改对应关系！\"))
                           )
                           ((not (validate-autofit-inputs)) nil)
                           (T (done_dialog 1))
                         )
                       )"
                    )
                    (action_tile "btn_plot"
                      "(progn
                         (save-editor-fields)
                         (if (validate-autofit-inputs)
                           (progn
                             (setq inc-start (get_tile \"inc_start\")
                                   inc-step  (get_tile \"inc_step\"))
                             (done_dialog 5)
                           )
                         )
                       )"
                    )
                    (action_tile "btn_cancel" "(done_dialog 0)")

                    ;; 启动主面板
                    (setq dlg-status (start_dialog))

                    ;; 处理临时隐藏面板的交互动作
                    (cond
                      ;; 2: 定位查看当前图框
                      ((= dlg-status 2)
                       (setq loc-row  (nth cur-idx rows)
                             loc-blk  (tbp:row-blk loc-row)
                             old-ctr  (getvar "VIEWCTR")
                             old-size (getvar "VIEWSIZE"))
                       (setvar "CMDECHO" 0)
                       (sssetfirst nil nil)
                       (command "_.ZOOM" "_O" loc-blk "")
                       (command "_.ZOOM" "0.85x")
                       (setq zoomed-p T)
                       (redraw loc-blk 3)
                       (setq *tbp-hl-list* (list loc-blk))
                       (getstring
                         (strcat "\n[定位查看] 第 " (itoa (1+ cur-idx)) " 个图框"
                                 " (图号:" (if no-tag   (tbp:row-cur loc-row "NO")   "-")
                                 " | 图名:" (if name-tag (tbp:row-cur loc-row "NAME") "-")
                                 " | 规格:" (if size-tag (tbp:row-cur loc-row "SIZE") "-")
                                 " | 日期:" (if date-tag (tbp:row-cur loc-row "DATE") "-")
                                 ")，按回车/空格返回面板: "))
                       (redraw loc-blk 4)
                       (setq *tbp-hl-list* nil)
                       (command "_.ZOOM" "_C" "_non" old-ctr old-size)
                       (setq zoomed-p nil)
                       (setvar "CMDECHO" old-cmdecho)
                      )

                      ;; 3 / 4: 图上量取【图名】或【工程名】方框宽度
                      ((or (= dlg-status 3) (= dlg-status 4))
                       (setq loc-row (nth cur-idx rows)
                             cur-sx  (tbp:row-orig-num loc-row "SX" 1.0))
                       (princ (strcat "\n[量取格宽] 请在图框上点选「"
                                      (if (= dlg-status 3) "图名" "工程名")
                                      "」方框左右两点（ESC/回车取消）:"))
                       (setq p1 (getpoint "\n  请点选方框左侧边界点: "))
                       (if p1
                         (setq p2 (getpoint p1 "\n  请点选方框右侧边界点: "))
                         (setq p2 nil)
                       )
                       (if (and p1 p2)
                         (progn
                           (setq meas-d (distance (list (car p1) (cadr p1)) (list (car p2) (cadr p2))))
                           (if (> meas-d 1e-4)
                             (if (= dlg-status 3)
                               (setq name-norm-maxw (/ meas-d cur-sx)
                                     name-fit-on    "1"
                                     *TBP-SESS-NAME-MAXW* name-norm-maxw
                                     *TBP-SESS-NAME-FIT*  "1")
                               (setq proj-norm-maxw (/ meas-d cur-sx)
                                     proj-fit-on    "1"
                                     *TBP-SESS-PROJ-MAXW* proj-norm-maxw
                                     *TBP-SESS-PROJ-FIT*  "1")
                             )
                           )
                         )
                       )
                      )

                      ;; 5: 打开【批量打印】子面板
                      ((= dlg-status 5)
                       (setq plt-status (run-plot-dialog))
                       (if (= plt-status 1)
                         (setq dlg-status 6) ;; 确认开始批量打印，退出主面板循环
                         (setq dlg-status 2) ;; 返回主面板
                       )
                      )
                    )
                  )
                )
              )

              ;; 卸载面板资源
              (unload_dialog dcl-id)
              (setq dcl-id -1)

              ;; 第 4 步：执行更新到图框 或 批量打印
              (cond
                ;; 仅更新到图框
                ((= dlg-status 1)
                 (apply-updates-to-blocks)
                )

                ;; 批量打印流程
                ((= dlg-status 6)
                 ;; 如勾选打印前自动更新且有变更，先写入图框属性与字号
                 (if (and (= plt-save "1") (> (count-dirty-rows) 0))
                   (apply-updates-to-blocks)
                 )

                 ;; 确定打印索引列表
                 (setq plt-idxs nil)
                 (cond
                   ((= plt-scope 1)
                    (setq plt-idxs (list cur-idx))
                   )
                   ((= plt-scope 2)
                    (setq plt-idx (1- plt-from))
                    (while (< plt-idx plt-to)
                      (setq plt-idxs (cons plt-idx plt-idxs)
                            plt-idx  (1+ plt-idx))
                    )
                    (setq plt-idxs (reverse plt-idxs))
                   )
                   (T
                    (setq plt-idx 0)
                    (while (< plt-idx total)
                      (setq plt-idxs (cons plt-idx plt-idxs)
                            plt-idx  (1+ plt-idx))
                    )
                    (setq plt-idxs (reverse plt-idxs))
                   )
                 )

                 ;; 展开 ~/ 路径并确保 PDF 输出目录存在
                 (if (= plt-mode 0)
                   (setq plt-dir (tbp:strip-trailing-slash (tbp:expand-home-path plt-dir)))
                 )
                 (if (and (= plt-mode 0) (not (tbp:ensure-dir plt-dir)))
                   (princ (strcat "\n[错误] 无法创建或访问 PDF 输出目录: " plt-dir
                                  "\n请先手动创建该目录或修改路径后重试。\n"))
                   (progn
                     (setvar "CMDECHO" (if (= plt-verbose "1") 1 0))
                     (setq plt-ok-cnt     0
                           plt-fail-cnt   0
                           plt-used-paths nil
                           plt-step-num   0
                           plt-total-cnt  (length plt-idxs))

                     (princ "\n\n================ 批量打印开始 ================")
                     (princ (strcat "\n待打印张数: " (itoa plt-total-cnt) " 张"
                                    " | 输出设备: " plt-dev
                                    " | 打印样式: " plt-ctb
                                    " | 纸张匹配: " (if (= plt-auto-paper "1") "按图纸规格自动匹配" plt-paper)
                                    " | 线宽: " (if (= plt-lw "1") "是" "否")))
                     (if (= plt-mode 0)
                       (princ (strcat "\n输出目录: " plt-dir
                                      " | 覆盖旧文件: " (if (= plt-overwrite "1") "是(同批防重名)" "否(自动加后缀)")
                                      " | PDF字体模式: "
                                      (cond
                                        ((= plt-fixfont 0) "保留CAD原字体(PDFSHX=0)")
                                        ((= plt-fixfont 1) "仅修复缺失字体")
                                        (T                 "强制转SHX矢量")
                                      )))
                     )

                     ;; 导出 PDF 时执行 3 档字体处理与样式诊断（打印结束及异常时自动还原）
                     (if (= plt-mode 0)
                       (setq pdf-font-state (tbp:prepare-pdf-fonts plt-fixfont))
                     )

                     (foreach plt-idx plt-idxs
                       (setq plt-step-num (1+ plt-step-num)
                             plt-row (nth plt-idx rows)
                             plt-base (tbp:make-pdf-basename
                                        plt-name-rule
                                        plt-idx
                                        (if no-tag   (tbp:row-cur plt-row "NO")   "")
                                        (if name-tag (tbp:row-cur plt-row "NAME") ""))
                             plt-pdf-path (if (= plt-mode 0)
                                            (tbp:resolve-pdf-path plt-dir plt-base (= plt-overwrite "1") plt-used-paths)
                                            ""))
                       (if (= plt-mode 0)
                         (setq plt-used-paths (cons (strcase plt-pdf-path) plt-used-paths))
                       )

                       ;; 打印前先输出进度提示，便于实时观察每张执行情况
                       (princ (strcat "\n\n>>> [" (itoa plt-step-num) "/" (itoa plt-total-cnt) "] "
                                      "开始打印 #" (tbp:pad-int (1+ plt-idx) 2)
                                      " | 图号:" (if no-tag (tbp:row-cur plt-row "NO") "-")
                                      " | 规格:" (if size-tag (tbp:row-cur plt-row "SIZE") "-")
                                      (if (= plt-mode 0) (strcat " -> " plt-pdf-path) "")))

                       ;; 单张异常隔离：任何单张报错都不会中断后续图框继续打印
                       (if vl-catch-all-apply
                         (progn
                           (setq plt-safe-res
                             (vl-catch-all-apply 'tbp:plot-single-block
                               (list
                                 (tbp:row-blk plt-row)
                                 (if size-tag (tbp:row-cur plt-row "SIZE") "")
                                 plt-mode
                                 plt-dev
                                 plt-paper
                                 (= plt-auto-paper "1")
                                 plt-orient
                                 plt-scale-val
                                 plt-ctb
                                 (= plt-lw "1")
                                 plt-pdf-path)))
                           (if (and vl-catch-all-error-p (vl-catch-all-error-p plt-safe-res))
                             (progn
                               (while (> (getvar "CMDACTIVE") 0) (command))
                               (setq plt-res
                                 (list nil plt-paper
                                       (if vl-catch-all-error-message
                                         (vl-catch-all-error-message plt-safe-res)
                                         "单张打印过程抛出异常")))
                             )
                             (setq plt-res plt-safe-res)
                           )
                         )
                         (setq plt-res
                           (tbp:plot-single-block
                             (tbp:row-blk plt-row)
                             (if size-tag (tbp:row-cur plt-row "SIZE") "")
                             plt-mode
                             plt-dev
                             plt-paper
                             (= plt-auto-paper "1")
                             plt-orient
                             plt-scale-val
                             plt-ctb
                             (= plt-lw "1")
                             plt-pdf-path))
                       )

                       (if (nth 0 plt-res)
                         (progn
                           (setq plt-ok-cnt (1+ plt-ok-cnt))
                           (princ (strcat "\n  #" (tbp:pad-int (1+ plt-idx) 2)
                                          " [成功] 纸张:" (nth 1 plt-res)
                                          " -> " (nth 2 plt-res)))
                         )
                         (progn
                           (setq plt-fail-cnt (1+ plt-fail-cnt))
                           (princ (strcat "\n  #" (tbp:pad-int (1+ plt-idx) 2)
                                          " [失败] 纸张:" (nth 1 plt-res)
                                          " | 原因: " (nth 2 plt-res)))
                         )
                       )

                       ;; 张间短暂缓冲 500ms，防止 macOS PDF 打印引擎尚未释放前下一张抢占失败
                       (if (< plt-step-num plt-total-cnt)
                         (if command-s
                           (command-s "_.DELAY" 500)
                           (command "_.DELAY" 500)
                         )
                       )
                     )

                     ;; 还原临时修改的文字样式表与 PDFSHX 变量，确保原图纸零改动
                     (if pdf-font-state
                       (progn
                         (tbp:restore-pdf-fonts pdf-font-state)
                         (setq pdf-font-state nil)
                       )
                     )

                     (setvar "CMDECHO" old-cmdecho)
                     (princ (strcat "\n=============================================="
                                    "\n批量打印完成：成功 " (itoa plt-ok-cnt)
                                    " 张，失败 " (itoa plt-fail-cnt)
                                    " 张（共 " (itoa plt-total-cnt) " 张）。\n"))
                   )
                 )
                )

                ;; 取消
                (T
                 (princ "\n已取消修改，未改动任何图框。")
                )
              )
            )
          )
        )
      )
    )
  )
  (princ)
)


;;; ============================================================================
;;; 加载提示
;;; ============================================================================
(princ "\n[BatchTitleBlockPanel.lsp 已加载] 输入 GTBP 打开图框属性批量修改与打印面板。")
(princ)
