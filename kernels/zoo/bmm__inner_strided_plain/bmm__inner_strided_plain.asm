{# kept isa:scratch-roundtrip: split residuals retain the FP32 differences of nearly tied logits. #}
{% set full = cr.width ~ '.L' %}
{% set tail = cr.width ~ '.H' %}
{% set one = cr.strides ~ '.H' %}
{% set qs = cr.scratch_fmt ~ '.L' %}
{% set qe = cr.scratch_fmt ~ '.H' %}
{% set nt = (s0_n + 127) // 128 %}
{% set dotds = cr.strides ~ '.L' %}
{% set keys_per_row = 128 // s0_k %}
{% set fast = in1_d2 % 128 == 0 and s0_n % keys_per_row == 0 %}
{% macro num(reg, value) %}
    SET {{ reg }} CR0 ;;
{% for shift in [28,21,14,7,0] %}
{% if value >= 2 ** (shift + 7) %}{% for bit in range(7) %}    ADD {{ reg }} {{ reg }} {{ reg }} ;;{% endfor %}{% endif %}
{% if (value // (2 ** shift)) % 128 %}    INC {{ reg }} {{ (value // (2 ** shift)) % 128 }} ;;{% endif %}
{% endfor %}
{% endmacro %}
{% macro lut(table) %}
    SUB LR12 LR0 CR1 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ table }} LR12 ; INC LR12 1 ;;
{% endfor %}
{% endmacro %}
{% macro masklane(dst, src) %}
    SET {{ dst }} CR0 ;;
    INC.MODP2 {{ dst }} {{ src }} 7 ;;
{% endmacro %}
{% macro step_plane() %}
{% if nt == 256 %}    INC LR11 128 ;;
{% endif %}INC LR11 {{ 128 if nt == 256 else nt }}
{%- endmacro %}
{% macro split(ds) %}
    ACTIVATE.QUANTIZE identity {{ ds }} {{ qs }} {{ cr.work }} LR7 ; SET LR11 LR7 ;;
{% for i in range(3) %}
    LD.MULT R1 LR11 {{ cr.work }} ;;
    MULT.VE LR6 CR1 0 LR0 {{ ds }} {{ qs }} ; ACC.SUB ; {{ step_plane() }} ; ACTIVATE.QUANTIZE identity {{ ds }} {{ qs }} {{ cr.work }} LR11 ;;
{% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR6 CR0 ;;
    DEC LR4 1 ; INC LR6 128 ; SET LR15 CR0 ;;
    {{ lut(cr.lut_exp2) }}
    {{ num('LR11', 4*nt+2) }}
    MULT.VE LR0 CR0 0 LR0 {{ full }} {{ qs }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE exp2 {{ one }} {{ qs }} {{ cr.work }} LR11 ;;
{{ num('LR13', out0_d1) }}
head:
    {{ num('LR5', s0_m) }}
query:
{% if in1_d2 % 128 %}    {{ num('LR14', in1_d2) }}{% endif %}
    LD.MULT R0 LR2 {{ cr.in0 }} ;;
    {{ masklane('LR7', 'LR1') }}
    BEQ LR7 CR0 query_ready ;;
    {{ num('LR10', 0x03020100) }}
    {{ num('LR11', 0x07060504) }}
    SET LR8 LR10 ; SET LR9 LR11 ;;
    {{ num('LR12', 4*nt) }}
    ADDB LRD8 LR7 ;;
{% for i in range(s0_k // 8) %}
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD8 LRD10 0{% if not loop.first %} ; ADDBI LRD8 8 ; ADDBI LRD10 8{% endif %}{% if loop.last %} ; ACTIVATE.QUANTIZE identity {{ dotds }} {{ cr.qf_in0 }}.L {{ cr.work }} LR12{% endif %} ;;
{% endfor %}
    LD.MULT R0 LR12 {{ cr.work }} ;;
query_ready:
    SET LR8 LR3 ; SET LR9 LR15 ; SET LR7 CR0 ;;
    LD.MULT.CYCLIC LR8 {{ cr.in1 }} LR0 ;;
    {{ num('LR12', nt-1) }}
tile:
{% if fast %}
    SET LR11 CR0 ; BEQ LR7 LR12 fast_tail ;;
    {{ num('LR10', 128 // keys_per_row) }}
    B fast_setup ;;
fast_tail:
    {{ num('LR10', ((s0_n-1)%128+1) // keys_per_row) }}
fast_setup:
    DEC LR11 1 ; BEQ LR10 CR1 fast_last ;;
{% macro keygroup(next=false) %}
{% for i in range(keys_per_row) %}
    MULT.RC.VV LR12 R0 0 LR0 {{ dotds }} {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR11 {{ dotds }} ; INC LR11 1 ; {% if i == 0 %}SET LR12 CR0{% else %}INC LR12 {{ s0_k }}{% endif %}{% if loop.last %} ; INC LR8 1{% if next %} ; LD.MULT.CYCLIC LR8 {{ cr.in1 }} LR0 ; BGT.S LR10 CR1 fast_group{% endif %}{% elif i == 0 and next %} ; DEC LR10 1{% endif %} ;;
{% endfor %}
{% endmacro %}
fast_inner:
{% for i in range(keys_per_row) %}
    MULT.RC.VV LR12 R0 0 LR0 {{ dotds }} {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR11 {{ dotds }} ; INC LR11 1 ; {% if i == 0 %}SET LR12 CR0{% else %}INC LR12 {{ s0_k }}{% endif %}{% if loop.last %} ; INC LR8 1 ; LD.MULT.CYCLIC LR8 {{ cr.in1 }} LR0 ; BGT.S LR10 CR1 fast_inner{% elif i == 0 %} ; DEC LR10 1{% endif %} ;;
{% endfor %}
fast_last:
    {{ keygroup() }}
    {{ num('LR12', nt-1) }}
    BEQ LR7 LR12 logits_tail ;;
    LD.MULT.CYCLIC LR8 {{ cr.in1 }} LR0 ;;
{% else %}
    SET LR11 CR0 ; BEQ LR7 LR12 tail_dispatch ;;
    SET LR10 LR6 ; B dot ;;
tail_dispatch:
    {{ num('LR10', (s0_n - 1) % 128 + 1) }}
dot:
    SET LR10 LR10 ; SET LR12 CR0 ;;
    INC.MODP2 LR12 LR9 7 ;;
    MULT.RC.VV LR12 R0 0 LR0 {{ dotds }} {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR11 {{ dotds }} ; INC LR9 {{ s0_k }} ; DEC LR10 1 ;;
{% if in1_d2 % 128 %}
    BEQ LR9 LR14 key_wrap ;;
{% endif %}
    SET LR12 CR0 ;;
    INC.MODP2 LR12 LR9 7 ;;
    BNE LR12 CR0 key_done ;;
    INC LR8 1 ; B key_reload ;;
{% if in1_d2 % 128 %}
key_wrap:
    SET LR9 CR0 ; INC LR8 1 ;;
{% endif %}
key_reload:
    BNE LR10 CR0 key_reload_now ;;
    {{ num('LR12', nt-1) }}
    BEQ LR7 LR12 b_progress ;;
key_reload_now:
    LD.MULT.CYCLIC LR8 {{ cr.in1 }} LR0 ;;
key_done:
    INC LR11 1 ; BNE LR10 CR0 dot ;;
b_progress:
    {{ num('LR12', nt-1) }}
    BEQ LR7 LR12 logits_tail ;;
{% endif %}
    {{ split(full) }}
    INC LR7 1 ; B tile ;;
logits_tail:
    {{ split(tail) }}
    BNE LR5 CR1 b_saved ;;
    SET LR3 LR8 ; SET LR15 LR9 ;;
b_saved:
    {{ num('LR14', 11) }}
    {{ num('LR8', 4*nt) }}
    {{ num('LR10', 4*nt+1) }}

{# Recenter split logits with headroom before discarding distant scores. #}
max_start:
    SET LR7 CR0 ; LD.MULT R0 LR7 {{ cr.work }} ; BEQ LR12 CR0 max_single ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ qs }} ; AGG.MAX.FIRST LR0 {{ full }} ; INC LR7 1 ; LD.MULT R0 LR7 {{ cr.work }} ;;
max_loop:
    BEQ LR7 LR12 max_tail ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ qs }} ; AGG.MAX LR0 {{ full }} ; INC LR7 1 ; LD.MULT R0 LR7 {{ cr.work }} ; B max_loop ;;
max_tail:
    MULT.VE LR0 CR1 0 LR0 {{ tail }} {{ qs }} ; AGG.MAX LR0 {{ tail }} ; B max_store ;;
max_single:
    MULT.VE LR0 CR1 0 LR0 {{ tail }} {{ qs }} ; AGG.MAX.FIRST LR0 {{ tail }} ;;
max_store:
    ACTIVATE.QUANTIZE identity {{ one }} {{ qs }} {{ cr.work }} LR8 ;;
    LD.MULT R1 LR8 {{ cr.work }} ;;
    MULT.EE LR6 {{ cr.margin }} 0 LR0 {{ full }} {{ qs }} ; ACC.SUB.FIRST ;;
    MULT.EE LR6 {{ cr.margin }} 0 LR0 {{ full }} {{ qs }} ; ACC.MAX ; ACTIVATE.QUANTIZE identity {{ one }} {{ qs }} {{ cr.work }} LR10 ;;
    BEQ LR14 CR0 exp_start ;;
    SET LR7 CR0 ;;
{% macro delta(ds, factor, exp=false) %}
    SET LR11 LR7 ; LD.MULT R1 LR8 {{ cr.work }} ;;
    MULT.EE LR6 {{ factor }} 0 LR0 {{ ds }} {{ qs }} ; ACC.SUB.FIRST ; LD.MULT R0 LR11 {{ cr.work }} ;;
{% for i in range(4) %}
    MULT.VE LR0 {{ factor }} 0 LR0 {{ ds }} {{ qs }} ; ACC.ADD{% if not loop.last %} ; {{ step_plane() }} ; LD.MULT R0 LR11 {{ cr.work }}{% else %} ; LD.MULT R0 LR10 {{ cr.work }}{% endif %} ;;
{% endfor %}
    MULT.EE LR0 {{ factor }} 0 LR0 {{ ds }} {{ qs }} ; ACC.{{ 'SUB' if exp else 'ADD' }}{% if exp %} ; ACTIVATE.QUANTIZE exp2 {{ ds }} {{ qe }} {{ cr.work }} LR7{% endif %} ;;
{% endmacro %}
{% macro center(ds) %}
    {{ delta(ds, 'CR1') }}
    ADD LR11 LR10 CR1 ; LD.MULT R0 LR11 {{ cr.work }} ;;
    MULT.EE LR0 {{ cr.floor }} 0 LR0 {{ ds }} {{ qs }} ; ACC.MAX ;;
    {{ split(ds) }}
{% endmacro %}
center_loop:
    BEQ LR7 LR12 center_tail ;;
    {{ center(full) }}
    INC LR7 1 ; B center_loop ;;
center_tail:
    {{ center(tail) }}
    DEC LR14 1 ; B max_start ;;
exp_start:
    {{ lut(cr.lut_exp2) }}
    {{ num('LR12', nt-1) }}
    SET LR7 CR0 ;;
exp_loop:
    BEQ LR7 LR12 exp_tail ;;
    {{ delta(full, cr.log_scale, true) }}
    INC LR7 1 ; B exp_loop ;;
exp_tail:
    {{ delta(tail, cr.log_scale, true) }}
    {{ lut(cr.lut_reciprocal) }}
    {{ num('LR12', nt-1) }}
    MULT.VE LR0 CR0 0 LR0 {{ full }} {{ qe }} ; ACC.ADD.FIRST ; SET LR7 CR0 ; LD.MULT R0 LR7 {{ cr.work }} ;;
sum_loop:
    BEQ LR7 LR12 sum_tail ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ qe }} ; AGG.SUM LR0 {{ full }} ; INC LR7 1 ; LD.MULT R0 LR7 {{ cr.work }} ; B sum_loop ;;
sum_tail:
    MULT.VE LR0 CR1 0 LR0 {{ tail }} {{ qe }} ; AGG.SUM LR0 {{ tail }} ; ACTIVATE.QUANTIZE reciprocal {{ one }} {{ qe }} {{ cr.work }} LR8 ;;
    LD.MULT R1 LR8 {{ cr.work }} ; SET LR7 CR0 ;;
    LD.MULT.CYCLIC LR7 {{ cr.work }} LR0 ;;
{% macro norm(ds) %}
    MULT.RC.VE LR0 LR6 0 LR0 {{ ds }} {{ qe }} ; ACC.ADD.FIRST ; INC LR4 1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4
{%- endmacro %}
norm_loop:
    BEQ LR7 LR12 norm_tail ;;
    {{ norm(full) }} ; INC LR7 1 ; LD.MULT.CYCLIC LR7 {{ cr.work }} LR0 ; B norm_loop ;;
norm_tail:
    {{ norm(tail) }} ; INC LR1 {{ s0_k }} ;;
{% if in0_d2 % 128 %}
    {{ num('LR10', in0_d2) }}
    BEQ LR1 LR10 query_wrap ;;
{% endif %}
    SET LR10 CR0 ;;
    INC.MODP2 LR10 LR1 7 ;;
    BNE LR10 CR0 query_count ;;
    INC LR2 1 ;;
{% if in0_d2 % 128 %}
    B query_count ;;
query_wrap:
    SET LR1 CR0 ; INC LR2 1 ;;
{% endif %}
query_count:
    DEC LR5 1 ; BGT.S LR5 CR1 query ;;
head_count:
    DEC LR13 1 ; BGT.S LR13 CR1 head ;;
    HALT ;;
