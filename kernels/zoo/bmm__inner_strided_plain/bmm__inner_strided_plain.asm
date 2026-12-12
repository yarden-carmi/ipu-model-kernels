# kept isa:scratch-roundtrip: NX8 residual planes preserve near ties across chunks that cannot coexist in R_ACC.
{% set full = cr.width ~ '.L' %}
{% set tail = cr.width ~ '.H' %}
{% set one = cr.strides ~ '.H' %}
{% set qs = cr.scratch_fmt ~ '.L' %}
{% set qe = cr.scratch_fmt ~ '.H' %}
{% set nt = (s0_n + 127) // 128 %}
{% set aq = (in0_d2 + 127) // 128 %}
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
{% macro step_plane() %}
{% if nt == 256 %}    INC LR11 128 ;;
{% endif %}INC LR11 {{ 128 if nt == 256 else nt }}
{%- endmacro %}
{% macro split(ds, reg='R1', lane='LR6') %}
    ACTIVATE.QUANTIZE identity {{ ds }} {{ qs }} {{ cr.work }} LR7 ; SET LR11 LR7 ;;
{% for i in range(2) %}
    LD.MULT {{ reg }} LR11 {{ cr.work }} ;;
    MULT.VE {{ lane }} CR1 0 LR0 {{ ds }} {{ qs }} ; ACC.SUB ; {{ step_plane() }} ; ACTIVATE.QUANTIZE identity {{ ds }} {{ qs }} {{ cr.work }} LR11 ;;
{% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR6 CR0 ;;
    DEC LR4 1 ; INC LR6 128 ;;
    {{ lut(cr.lut_exp2) }}
    {{ num('LR11', 3*nt+2) }}
    MULT.VE LR0 CR0 0 LR0 {{ full }} {{ qs }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE exp2 {{ one }} {{ qs }} {{ cr.work }} LR11 ;;
{{ num('LR13', out0_d1) }}
head:
    {{ num('LR5', s0_m) }}
query:
    LD.MULT R0 LR2 {{ cr.in0 }} ;;
    SET LR7 CR0 ; SET LR10 LR1 ;;
    INC LR10 {{ s0_k - 3 }} ;;
    {{ num('LR12', nt-1) }}
{% macro mac(first=false, next=false, branch=false) %}
    MULT.RC.VE LR0 LR11 0 LR0 {{ full }} {{ cr.qf_in0 }}.L ; ACC.ADD{{ '.FIRST' if first else '' }} ; INC LR11 1{% if next %} ; LD.MULT.CYCLIC LR8 {{ cr.in1 }} LR0 ; ADD LR8 LR8 LR9{% endif %}{% if branch %} ; BLT.S LR11 LR10 reduce{% endif %} ;;
{% endmacro %}
    {{ num('LR9', nt) }}
tile:
    ADD LR8 LR3 LR7 ; SET LR11 LR1 ;;
    LD.MULT.CYCLIC LR8 {{ cr.in1 }} LR0 ; DEC LR11 1 ;;
    {{ mac(true, true) }}
reduce:
    {{ mac(false, true, true) }}
    {{ mac() }}
    BEQ LR7 LR12 logits_tail ;;
    {{ split(full) }}
    INC LR7 1 ; B tile ;;
logits_tail:
    {{ split(tail) }}
    {{ num('LR14', 9) }}
    {{ num('LR8', 3*nt) }}
    {{ num('LR10', 3*nt+1) }}

{# Keep one leading plane and two residual planes. Recenter with headroom
   before clipping distant scores so near ties survive across tiles. #}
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
    MULT.EE LR6 {{ cr.margin }} 0 LR0 {{ one }} {{ qs }} ; ACC.SUB.FIRST ;;
    MULT.EE LR6 {{ cr.margin }} 0 LR0 {{ one }} {{ qs }} ; ACC.MAX ; ACTIVATE.QUANTIZE identity {{ one }} {{ qs }} {{ cr.work }} LR10 ;;
    BEQ LR14 CR0 exp_start ;;
    SET LR7 CR0 ;;
{% macro delta(ds, factor, exp=false) %}
    MULT.EE LR6 {{ factor }} 0 LR0 {{ ds }} {{ qs }} ; ACC.SUB.FIRST ; SET LR11 LR7 ; LD.MULT R0 LR11 {{ cr.work }} ;;
{% for i in range(3) %}
    MULT.VE LR0 {{ factor }} 0 LR0 {{ ds }} {{ qs }} ; ACC.ADD{% if not loop.last %} ; {{ step_plane() }} ; LD.MULT R0 LR11 {{ cr.work }}{% else %} ; LD.MULT R0 LR10 {{ cr.work }}{% endif %} ;;
{% endfor %}
    MULT.EE LR0 {{ factor }} 0 LR0 {{ ds }} {{ qs }} ; ACC.{{ 'SUB' if exp else 'ADD' }}{% if exp %} ; ACTIVATE.QUANTIZE exp2 {{ ds }} {{ qe }} {{ cr.work }} LR7{% else %} ; ADD LR11 LR10 CR1 ; LD.MULT R0 LR11 {{ cr.work }}{% endif %} ;;
{% endmacro %}
{% macro center(ds) %}
    {{ delta(ds, 'CR1') }}
    MULT.EE LR0 {{ cr.floor }} 0 LR0 {{ ds }} {{ qs }} ; ACC.MAX ;;
    {{ split(ds, 'R0', 'LR0') }}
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
    {{ norm(tail) }} ; DEC LR5 1 ;;
    BEQ LR5 CR0 next_head ;;
    {{ num('LR8', aq) }}
    ADD LR2 LR2 LR8 ; B query ;;
next_head:
    DEC LR13 1 ;;
    BEQ LR13 CR0 done ;;
    {{ num('LR8', (s0_m-1)*aq) }}
    {{ num('LR9', s0_k*nt) }}
    SUB LR2 LR2 LR8 ; ADD LR3 LR3 LR9 ;;
    INC LR1 {{ s0_k }} ;;
    BNE LR1 LR6 head ;;
    SET LR1 CR0 ; INC LR2 1 ; B head ;;
done:
    HALT ;;
