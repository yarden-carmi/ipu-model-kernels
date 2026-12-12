{% set k = s0_k %}
{% set tiles = (s0_n + 127)//128 %}
{% set arows = (in0_d2 + 127)//128 %}
{% set btile = (in1_d1 + 127)//128 %}
{% set full = cr.widths ~ '.L' %}
{% set tail = cr.widths ~ '.H' %}
{% set one = cr.steps ~ '.H' %}
{% set q = cr.workfmt ~ '.L' %}
{% set e = cr.workfmt ~ '.H' %}
{% macro number(reg, v) %}
    SET {{ reg }} CR0 ;;
{% for bit in range(30, -1, -1) %}
{% if v // (2 ** bit) %}
{% if v // (2 ** (bit+1)) %}    ADD {{ reg }} {{ reg }} {{ reg }} ;;{% endif %}
{% if v // (2 ** bit) % 2 %}    INC {{ reg }} 1 ;;{% endif %}
{% endif %}
{% endfor %}
{% endmacro %}
{% macro step(reg, v, tmp) %}
{% if 0 < v <= 127 %}    INC {{ reg }} {{ v }} ;;
{% elif -127 <= v < 0 %}    DEC {{ reg }} {{ -v }} ;;
{% elif v %}
{{ number(tmp, v if v > 0 else -v) }}
    {{ 'ADD' if v > 0 else 'SUB' }} {{ reg }} {{ reg }} {{ tmp }} ;;
{% endif %}
{% endmacro %}
{% macro lut(table) %}
    SET LR6 CR0 ;;
    DEC LR6 1 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ table }} LR6 ; INC LR6 1 ;;
{% endfor %}
{% endmacro %}
{% macro mac(first=false) %}
    MULT.RC.VE LR0 LR4 0 LR0 {{ full }} {{ cr.qf_in1 }}.L ; ACC.ADD{{ '.FIRST' if first else '' }} ;
{%- endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR9 CR0 ;;
    INC LR1 128 ; SET LR10 CR0 ; SET LR14 CR0 ;;
    DEC LR10 1 ; SET LR7 {{ cr.sizes }}.H ;;
    DEC LR7 1 ;;
{{ number('LR13', out0_d0) }}
batch:
    SET LR15 CR0 ;;
{{ number('LR12', out0_d1) }}
head:
    SET LR8 LR14 ; SET LR11 {{ cr.sizes }}.L ;;
query:
    LD.MULT R0 LR8 {{ cr.in0 }} ; SET LR2 CR0 ; SET LR6 LR9 ;;
    DEC LR2 1 ;;
tile:
    SET LR4 LR15 ; SET LR5 LR15 ; INC LR2 1 ; LD.MULT.CYCLIC LR6 {{ cr.in1 }} LR0 ;;
    SET LR3 LR6 ; INC LR5 {{ k-3 }} ; DEC LR4 1 ;;
    {{ mac(true) }} LD.MULT.CYCLIC LR3 {{ cr.in1 }} LR0 ; ADD LR3 LR3 {{ cr.sizes }}.H ; INC LR4 1 ;;
feature:
    {{ mac() }} LD.MULT.CYCLIC LR3 {{ cr.in1 }} LR0 ; ADD LR3 LR3 {{ cr.sizes }}.H ; INC LR4 1 ; BLT.S LR4 LR5 feature ;;
{% macro save_logit(ds) %}
    {{ mac() }} INC LR4 1 ; ADD LR3 LR2 {{ cr.sizes }}.H ; ACTIVATE.QUANTIZE identity {{ ds }} {{ q }} {{ cr.work }} LR2 ;;
    LD.MULT R1 LR2 {{ cr.work }} ;;
    MULT.VE LR1 CR1 0 LR0 {{ ds }} {{ q }} ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{ ds }} {{ q }} {{ cr.work }} LR3 ;
{%- endmacro %}
    BEQ LR2 LR7 dot_tail ;;
    {{ save_logit(full) }} INC LR6 1 ; B tile ;;
dot_tail:
    {{ save_logit(tail) }} ;;

{# Keep only one query's logits and overwrite them with exponentials. #}
    SET LR2 CR0 ; SUB LR5 LR7 CR1 ; LD.MULT R0 LR0 {{ cr.work }} ;;
{% if tiles > 1 %}
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; AGG.MAX.FIRST LR0 {{ full }} ; INC LR2 1 ; LD.MULT R0 LR2 {{ cr.work }} ;;
{% if tiles > 2 %}
max_more:
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; AGG.MAX LR0 {{ full }} ; INC LR2 1 ; LD.MULT R0 LR2 {{ cr.work }} ; BLT.S LR2 LR5 max_more ;;
{% endif %}
{% endif %}
    MULT.VE LR0 CR1 0 LR0 {{ tail }} {{ q }} ; AGG.MAX{{ '.FIRST' if tiles == 1 else '' }} LR0 {{ tail }} ; INC LR2 1 ;;
    ADD LR3 LR2 {{ cr.sizes }}.H ; ACTIVATE.QUANTIZE identity {{ one }} {{ q }} {{ cr.work }} LR3 ;;
{{ lut(cr.lut_exp2) }}
    LD.MULT R1 LR3 {{ cr.work }} ;;
    SET LR3 LR7 ;;
    LD.MULT R0 LR0 {{ cr.work }} ; SET LR2 CR0 ;;
{% macro exponent(ds, more) %}
    MULT.VE LR0 {{ cr.scale }} 0 LR0 {{ ds }} {{ q }} ; ACC.ADD.FIRST ; LD.MULT R0 LR3 {{ cr.work }} ; INC LR3 1 ;;
    MULT.EE LR1 {{ cr.scale }} 0 LR0 {{ ds }} {{ q }} ; ACC.SUB ;;
    MULT.VE LR0 {{ cr.scale }} 0 LR0 {{ ds }} {{ q }} ; ACC.ADD ; ACTIVATE.QUANTIZE exp2 {{ ds }} {{ e }} {{ cr.work }} LR2 ;;
{% if more %}    INC LR2 1 ; LD.MULT R0 LR2 {{ cr.work }} ; BLT.S LR2 LR5 exp_more ;;{% endif %}
{% endmacro %}
{% if tiles > 1 %}
exp_more:
{{ exponent(full, true) }}
{% endif %}
{{ exponent(tail, false) }}

{{ lut(cr.lut_reciprocal) }}
    SET LR2 CR0 ; LD.MULT R0 LR0 {{ cr.work }} ;;
{% if tiles > 1 %}
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ e }} ; AGG.SUM.FIRST LR0 {{ full }} ; INC LR2 1 ; LD.MULT R0 LR2 {{ cr.work }} ;;
{% if tiles > 2 %}
sum_more:
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ e }} ; AGG.SUM LR0 {{ full }} ; INC LR2 1 ; LD.MULT R0 LR2 {{ cr.work }} ; BLT.S LR2 LR5 sum_more ;;
{% endif %}
{% endif %}
    MULT.VE LR0 CR1 0 LR0 {{ tail }} {{ e }} ; AGG.SUM{{ '.FIRST' if tiles == 1 else '' }} LR0 {{ tail }} ; ADD LR3 LR2 {{ cr.sizes }}.H ;;
    INC LR3 1 ; ACTIVATE.QUANTIZE reciprocal {{ one }} {{ e }} {{ cr.work }} LR3 ;;
    LD.MULT R1 LR3 {{ cr.work }} ;;
    LD.MULT.CYCLIC LR0 {{ cr.work }} LR0 ; SET LR2 CR0 ;;
{% macro normalize(ds) %}
    MULT.RC.VE LR0 LR1 0 LR0 {{ ds }} {{ e }} ; ACC.ADD.FIRST ; INC LR10 1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ;
{%- endmacro %}
{% if tiles > 1 %}
normalize_more:
    {{ normalize(full) }} INC LR2 1 ; LD.MULT.CYCLIC LR2 {{ cr.work }} LR0 ;;
    BLT.S LR2 LR7 normalize_more ;;
{% endif %}
    {{ normalize(tail) }} ADD LR8 LR8 {{ cr.steps }}.L ; DEC LR11 1 ; BNE LR11 CR1 query ;;
{{ step('LR9', k*btile, 'LR3') }}
    DEC LR12 1 ; BEQ LR12 CR1 batch_end ; INC LR15 {{ k }} ;;
    BLT.S LR15 LR1 head ;;
    SET LR15 CR0 ; INC LR14 1 ; B head ;;
batch_end:
    DEC LR13 1 ; BEQ LR13 CR1 finish ;;
{{ step('LR14', (in0_d1*arows if in0_d0 > 1 else 0) - ((out0_d1-1)*k)//128, 'LR3') }}
{{ step('LR9', (in1_d2 if in1_d0 > 1 else 0)*btile - out0_d1*k*btile, 'LR3') }}
    B batch ;;
finish:
    HALT ;;
