{% set qi = cr.qf_in0 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set ds = cr.full ~ '.L' %}
{% set dt = cr.tail ~ '.L' %}
{# scratch rows: hi parts 0..LO-1 (token-major, one row per (token, block)), lo parts LO..TO-1, transposed lo TO.. #}
{% set LO = out0_d1 * 6 %}
{% set TO = LO * 2 %}

{# Add a constant to LR reg, in words of at most 255 (one LR write per word). #}
{% macro addn(reg, n) %}
{% for i in range((n + 254) // 255) %}    INC {{ reg }} {{ [255, n - 255 * i] | min }} ;;
{% endfor %}
{% endmacro %}

{# One tap = one word: multiply the weight row loaded by the word before by input lane LR10 (the LR writes
   of this word are already seen by the MULT, so LR10 steps from the second tap on), and load the next weight
   row (LD and MULT in one word: the row is one ahead). Tap 1 counts ky (LR4); the last tap ends the ky loop. #}
{% macro tap(k) %}
    MULT.RC.VE LR0 LR10 0 LR0 {{ ds }} {{ qi }} ; ACC.ADD ; LD.MULT.CYCLIC LR11 {{ cr.weights }} LR0 ; INC LR11 1
{%- if k == 0 %} ; INC LR9 2{% endif %}
{%- if k == 1 %} ; INC LR10 1 ; INC LR4 1{% endif %}
{%- if k >= 2 %} ; INC LR10 1{% endif %}
{%- if k == 15 %} ; BLT.S LR4 {{ cr.kh }} ky_loop{% endif %} ;;
{% endmacro %}

    SET LR0 CR0 ;;

# ---- class token: S row cb (token 0) = class embedding row of block cb
    SET LR3 CR0 ;;
    SET LR12 CR0 ;;
cls_loop:
    SET LR11 LR12 ;;
{{ addn('LR11', 769) }}
    LD.MULT.CYCLIC LR11 {{ cr.weights }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ ds }} {{ qi }} ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE identity {{ ds }} {{ qo }} {{ cr.S }} LR3 ;;
    LD.MULT.CYCLIC LR3 {{ cr.S }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ ds }} {{ qo }} ; ACC.SUB ;;
    SET LR15 LR3 ;;
{{ addn('LR15', LO) }}
    ACTIVATE.QUANTIZE identity {{ ds }} {{ qo }} {{ cr.S }} LR15 ;;
    INC LR3 1 ;;
{{ addn('LR12', 770) }}
    BLT.S LR3 {{ cr.blocks }} cls_loop ;;

# ---- tokens 1..196: token (oy, ox) = patch oy*14+ox, one S row per (token, block)
    SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR6 CR0 ; SET LR7 CR0 ;;
    SET LR13 CR0 ;;
    INC LR13 6 ;;
tok:
    SET LR3 CR0 ;;
    SET LR12 CR0 ;;
cb_loop:
    SET LR11 LR12 ;;
    LD.MULT.CYCLIC LR11 {{ cr.weights }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ ds }} {{ qi }} ; ACC.ADD.FIRST ; INC LR11 1 ;;
    LD.MULT.CYCLIC LR11 {{ cr.weights }} LR0 ;;
    SET LR5 CR0 ; SET LR8 LR7 ;;
ch_loop:
    SET LR9 LR8 ; SET LR4 CR0 ;;
ky_loop:
    LD.MULT R0 LR9 {{ cr.in0 }} ; SET LR10 LR6 ;;
{% for kx in range(16) %}{{ tap(kx) }}{% endfor %}
    INC LR5 1 ;;
{{ addn('LR8', 448) }}
    BLT.S LR5 {{ cr.in0_d1 }} ch_loop ;;
    ADD LR14 LR13 LR3 ;;
    ACTIVATE.QUANTIZE identity {{ ds }} {{ qo }} {{ cr.S }} LR14 ;;
    LD.MULT.CYCLIC LR14 {{ cr.S }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ ds }} {{ qo }} ; ACC.SUB ;;
    SET LR15 LR14 ;;
{{ addn('LR15', LO) }}
    ACTIVATE.QUANTIZE identity {{ ds }} {{ qo }} {{ cr.S }} LR15 ;;
    INC LR3 1 ;;
{{ addn('LR12', 770) }}
    BLT.S LR3 {{ cr.blocks }} cb_loop ;;
    INC LR13 6 ;;
    INC LR1 1 ;;
    BLT.S LR1 {{ cr.pw }} ox_in ;;
    SET LR1 CR0 ; SET LR6 CR0 ;;
{{ addn('LR7', 31) }}
    INC LR2 1 ;;
    BLT.S LR2 {{ cr.pw }} tok ;;
    B p3 ;;
ox_in:
    INC LR6 16 ;;
    BLT.S LR6 {{ cr.lw }} tok ;;
    SET LR6 CR0 ;;
    INC LR7 1 ;;
    B tok ;;

# ---- phase 3: output row r = (c, half), c = cb*128 + cl, half = tokens half*128.. on lanes; r = c*2 + half.
# Each row: the hi part transposed from the S rows (tokens on lanes), plus the lo part transposed earlier.
# Mode lo: transpose the lo rows into the T rows (TO + r). Mode out: transpose hi, add T, store the output row.
# src pair LRD4 = (LR5:LR4): byte 7 (LR5 top) = cl; dst pair LRD2 = (LR3:LR2): byte 7 (LR3 top) = j.
{% macro out_row(mode, label, base_off, bound, dsx) %}
    SET LR6 LR9 ;;
{% if base_off %}{{ addn('LR6', base_off) }}{% endif %}
    SET LR2 CR0 ; SET LR3 CR0 ;;
    SET LR1 CR0 ;;
{{ label }}:
    LD.MULT.CYCLIC LR6 {{ cr.S }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ ds }} {{ qo }} ; ACC.RESHAPE LRD4 LRD2 7 ; INC LR6 6 ; INC LR1 1 ;;
    ADDBI LRD2 1 ; BLT.S LR1 {{ bound }} {{ label }} ;;
    SET LR14 LR7 ;;
{{ addn('LR14', TO) }}
{% if mode == 'out' %}
    LD.MULT.CYCLIC LR14 {{ cr.S }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ ds }} {{ qo }} ; ACC.ADD ;;
    ACTIVATE.QUANTIZE identity {{ dsx }} {{ qo }} {{ cr.out0 }} LR7 ;;
{% else %}
    ACTIVATE.QUANTIZE identity {{ dsx }} {{ qo }} {{ cr.S }} LR14 ;;
{% endif %}
    INC LR7 1 ;;
{% endmacro %}

{% macro nest(mode) %}
    SET LR9 CR0 ; SET LR7 CR0 ;;
{{ mode }}_cb:
    SET LR4 CR0 ; SET LR5 CR0 ;;
    SET LR8 CR0 ;;
{{ mode }}_cl:
{{ out_row(mode, mode ~ '_j0', LO if mode == 'lo' else 0, cr.lw, ds) }}
{{ out_row(mode, mode ~ '_j1', 768 + (LO if mode == 'lo' else 0), cr.tailn, dt) }}
    ADDBI LRD4 1 ; INC LR8 1 ;;
    BLT.S LR8 {{ cr.lw }} {{ mode }}_cl ;;
    INC LR9 1 ;;
    BLT.S LR9 {{ cr.blocks }} {{ mode }}_cb ;;
{% endmacro %}

p3:
{{ nest('lo') }}
{{ nest('out') }}
    HALT ;;
