{% set full = cr.widths ~ '.L' %}
{% set tail = cr.widths ~ '.H' %}
{% set scalar = cr.tiles ~ '.H' %}
{% set tiles = cr.tiles ~ '.L' %}
{% set logq = cr.work_qf ~ '.L' %}
{% set expq = cr.work_qf ~ '.H' %}
{% macro lut(table) %}
    SUB LR14 LR0 CR1 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ table }} LR14 ; INC LR14 1 ;;
{% endfor %}
{% endmacro %}
{% macro split(ds, setup='') %}
    ACTIVATE.QUANTIZE identity {{ ds }} {{ logq }} {{ cr.work }} LR14 {{ setup }} ;;
{% for i in range(4) %}
    LD.MULT.CYCLIC LR14 {{ cr.work }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ ds }} {{ logq }} ; ACC.SUB ; INC LR14 1 ; ACTIVATE.QUANTIZE identity {{ ds }} {{ logq }} {{ cr.work }} LR14 ;;
{% endfor %}
{% endmacro %}
{% macro mac(first) %}
    MULT.RC.VE LR0 LR11 0 LR0 {{ full }} {{ cr.qf_in0 }}.L ; ACC.ADD{{ '.FIRST' if first else '' }}
{%- endmacro %}
{% macro walk(tag) %}
    SET LR9 CR0 ; SUB LR10 LR13 CR1 ;;
    DEC LR10 5 ;;
    BEQ LR10 CR0 {{ tag }}_tail ;;
{{ tag }}_full:
    {{ caller(full) }}
    INC LR9 6 ;;
    BLT.S LR9 LR10 {{ tag }}_full ;;
{{ tag }}_tail:
    {{ caller(tail) }}
{% endmacro %}
{% macro aggregate(op, tag, q, plane) %}
    MULT.VE LR0 CR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ;;
{% call(ds) walk(tag) %}
    {% if plane %}ADD LR14 LR9 LR12 ; {% endif %}LD.MULT R0 {{ 'LR14' if plane else 'LR9' }} {{ cr.work }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ q }} ; AGG.{{ op }} LR0 {{ ds }} ;;
{% endcall %}
{% endmacro %}
{% macro reconstruct(ds, shift, factor, scaled=false) %}
    SET LR14 LR9 ; LD.MULT R0 LR14 {{ cr.work }} ;;
    MULT.VE LR0 {{ cr.scale if scaled else 'CR1' }} 0 LR0 {{ ds }} {{ logq }} ; ACC.ADD.FIRST ; INC LR14 1 ; LD.MULT R0 LR14 {{ cr.work }} ;;
    {% if shift == 'upper' %}
    MULT.EE LR8 {{ cr.scale }} 0 LR0 {{ ds }} {{ logq }} ; ACC.SUB ;;
    MULT.EE LR8 {{ cr.scale }} 0 LR0 {{ ds }} {{ logq }} ; ACC.SUB ;;
    {% else %}
    MULT.EE LR8 {{ factor }} 0 LR0 {{ ds }} {{ logq }} ; ACC.{{ shift }} ;;
    {% endif %}
{% for i in range(4) %}
    MULT.VE LR0 {{ cr.scale if scaled else 'CR1' }} 0 LR0 {{ ds }} {{ logq }} ; ACC.ADD{% if not loop.last %} ; INC LR14 1 ; LD.MULT R0 LR14 {{ cr.work }}{% endif %} ;;
{% endfor %}
{% endmacro %}
{% macro center(tag, op, factor) %}
    LD.MULT R1 LR13 {{ cr.work }} ;;
{% call(ds) walk(tag) %}
    {{ reconstruct(ds, op, factor) }}
    MULT.RC.VE LR8 {{ cr.floor }} 0 LR0 {{ ds }} {{ logq }} ; ACC.MAX ; INC LR14 1 ; ACTIVATE.QUANTIZE relu {{ ds }} {{ logq }} {{ cr.work }} LR14 ;;
    {{ split(ds, '; SET LR14 LR9') }}
{% endcall %}
    {{ aggregate('MAX',tag ~ '_max',logq,5) }}
    ACTIVATE.QUANTIZE identity {{ scalar }} {{ logq }} {{ cr.work }} LR13 ;;
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR8 CR0 ;;
    INC LR8 128 ; DEC LR1 1 ;;
    {{ lut(cr.lut_exp2) }}
    MULT.VE LR0 CR0 0 LR0 {{ full }} {{ logq }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE exp2 {{ full }} {{ logq }} {{ cr.work }} LR13 ;;
    LD.MULT.CYCLIC LR13 {{ cr.work }} LR8 ;;
    SET LR12 LR8 ;;
    INC LR12 128 ; MULT.VE LR0 CR0 0 LR0 {{ full }} {{ expq }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ full }} {{ expq }} {{ cr.work }} LR13 ;;
    LD.MULT.CYCLIC LR13 {{ cr.work }} LR12 ;;
head:
    SET LR5 LR2 ; SET LR6 LR15 ;;
row:
    LD.MULT R0 LR5 {{ cr.in0 }} ; SET LR9 CR0 ; SET LR14 CR0 ;;
tile:
    ADD LR10 LR4 LR9 ; SET LR11 LR3 ; SET LR12 LR3 ;;
    LD.MULT.CYCLIC LR10 {{ cr.in1 }} LR0 ; INC LR12 {{ s0_k - 3 }} ; DEC LR11 1 ;;
    {{ mac(true) }} ; ADD LR10 LR10 {{ tiles }} ; INC LR11 1 ; LD.MULT.CYCLIC LR10 {{ cr.in1 }} LR0 ;;
reduce:
    {{ mac(false) }} ; ADD LR10 LR10 {{ tiles }} ; INC LR11 1 ; LD.MULT.CYCLIC LR10 {{ cr.in1 }} LR0 ; BLT.S LR11 LR12 reduce ;;
    INC LR9 1 ;;
    BEQ LR9 {{ tiles }} last_tile ;;
    {{ mac(false) }} ; INC LR11 1 ;;
    {{ split(full) }}
    INC LR14 2 ; B tile ;;
last_tile:
    {{ mac(false) }} ; INC LR11 1 ;;
    {{ split(tail) }}
    BNE LR6 CR1 keep_head ;;
    ADD LR4 LR10 CR1 ;;
keep_head:

{# The zero seed makes this max nonnegative, so use a separate signed
   max for the initial bound: a negative maximum needs a negative origin. #}
    LD.MULT R0 LR0 {{ cr.work }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ tail if s0_n <= 128 else full }} {{ logq }} ; AGG.MAX.FIRST LR0 {{ tail if s0_n <= 128 else full }} ;;
{% call(ds) walk('initial_max') %}
    LD.MULT R0 LR9 {{ cr.work }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ logq }} ; AGG.MAX LR0 {{ ds }} ;;
{% endcall %}
    ACTIVATE.QUANTIZE identity {{ scalar }} {{ logq }} {{ cr.work }} LR13 ;;
    LD.MULT R0 LR13 {{ cr.work }} ;;
    MULT.EE LR0 CR1 0 LR0 {{ full }} {{ logq }} ; ACC.SUB.FIRST ;;
    MULT.EE LR0 CR1 0 LR0 {{ full }} {{ logq }} ; ACC.SUB ; ACTIVATE.QUANTIZE relu {{ scalar }} {{ logq }} {{ cr.work }} LR13 ;;
    SET LR12 CR0 ;;
    INC LR12 5 ;;
    {{ center('initial_center', 'ADD', 'CR1') }}
{# Keep the next shift below the true maximum. Clipping discarded logits
   prevents them from setting the scale as the positive residual shrinks. #}
    SET LR11 CR0 ;;
    INC LR11 13 ;;
refine:
    {{ center('shift', 'SUB', cr.lower) }}
    DEC LR11 1 ; BGT.S LR11 CR1 refine ;;

    {{ lut(cr.lut_exp2) }}
    LD.MULT R1 LR13 {{ cr.work }} ;;
{% call(ds) walk('exponentiate') %}
    {{ reconstruct(ds, 'upper', 'CR1', true) }}
    ACTIVATE.QUANTIZE exp2 {{ ds }} {{ expq }} {{ cr.work }} LR9 ;;
{% endcall %}
    {{ lut(cr.lut_reciprocal) }}
    {{ aggregate('SUM', 'sum', expq, 0) }}
    ACTIVATE.QUANTIZE reciprocal {{ scalar }} {{ expq }} {{ cr.work }} LR13 ;;
    LD.MULT R1 LR13 {{ cr.work }} ;;
    SET LR12 LR8 ;;
    INC LR12 128 ;;
{% call(ds) walk('normalize') %}
    LD.MULT.CYCLIC LR9 {{ cr.work }} LR0 ;;
    MULT.RC.VE LR0 LR8 0 LR0 {{ ds }} {{ expq }} ; ACC.ADD.FIRST ;;
    MULT.RC.VE LR12 CR1 0 LR0 {{ ds }} {{ expq }} ; ACC.SUB ; ACTIVATE.QUANTIZE {{ 'relu' if act_out0 | default('identity') == 'identity' else act_out0 }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
{% endcall %}
{% set step = (in0_d2 + 127) // 128 %}
{% for i in range(step // 255) %}
    INC LR5 255 ;;
{% endfor %}
    INC LR5 {{ step % 255 }} ; DEC LR6 1 ; BGT.S LR6 CR1 row ;;
    SET LR12 CR0 ; DEC LR7 1 ; BEQ LR7 CR1 done ;;
    INC LR12 {{ s0_k }} ;;
    INC.MODP2 LR3 LR12 7 ;;
    BNE LR3 CR0 head ;;
    INC LR2 1 ; B head ;;
done:
    HALT ;;
