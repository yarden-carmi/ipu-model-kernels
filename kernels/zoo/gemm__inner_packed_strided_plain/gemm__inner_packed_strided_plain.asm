{% set full = cr.dspec ~ '.L' %}
{% set one = cr.dspec ~ '.H' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% set q = cr.qf_aff ~ '.L' %}
{% macro ve(op, fmt=q, src='LR0') -%}
    MULT.VE LR0 CR1 0 {{ src }} {{ full }} {{ fmt }} ; ACC.{{ op }}
{%- endmacro %}
{% macro ee(op, index='LR0') -%}
    MULT.EE {{ index }} CR1 0 LR0 {{ full }} {{ q }} ; ACC.{{ op }}
{%- endmacro %}
{% macro vv(op, slot='LR0') -%}
    MULT.RC.VV {{ slot }} R0 0 LR0 {{ full }} {{ q }} ; ACC.{{ op }}
{%- endmacro %}
{% macro ld(ptr, base=cr.tmp) -%}
    LD.MULT R0 {{ ptr }} {{ base }}
{%- endmacro %}
{% macro cyc(ptr, slot='LR0', base=cr.tmp) -%}
    LD.MULT.CYCLIC {{ ptr }} {{ base }} {{ slot }}
{%- endmacro %}
{% macro save(ptr, ds=full, act='identity', base=cr.tmp, fmt=q) -%}
    ACTIVATE.QUANTIZE {{ act }} {{ ds }} {{ fmt }} {{ base }} {{ ptr }}
{%- endmacro %}
{% macro split(ptr, count, ds=full) %}
    {{ save(ptr, ds) }} ;;
{% for i in range(count - 1) %}
    {{ ld(ptr) }} ;;
    {{ ve('SUB') }} ; INC {{ ptr }} 1 ; {{ save(ptr, ds) }} ;;
{% endfor %}
{% endmacro %}
{% macro mac(scalar, first=false, extra='') -%}
    MULT.RC.VE LR0 {{ scalar }} 0 LR0 {{ full }} {{ qi }} ; ACC.ADD{% if first %}.FIRST{% endif %} ; {{ cyc('LR4', base=cr.w) }} ; INC LR4 1 {{ extra }} ;;
{%- endmacro %}
{% macro reduce() -%}
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; AGG.SUM LR0 {{ full }}
{%- endmacro %}
{% macro average(eps=false) %}
    SET LR2 CR0 ;;
    {{ split('LR2', 2, one) }}
    {{ ld('LR0') }} ;;
    {{ cyc('LR0', base=cr.aff) }} ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; LD.MULT R1 LR2 {{ cr.tmp }} ;;
    MULT.RC.VE LR0 LR11 0 LR0 {{ full }} {{ q }} ; ACC.ADD ; SET LR3 CR0 ;;
    INC LR3 4 ; {{ cyc('LR3', base=cr.aff) }} ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD ;;
    MULT.RC.VE LR0 LR11 0 LR0 {{ full }} {{ q }} ; ACC.ADD ;;
{% if eps %}
    SET LR3 CR1 ;;
    {{ ld('LR3', cr.aff) }} ;;
    {{ ve('ADD') }} ;;
{% endif %}
{% endmacro %}

{% for i in range(5) %}
    {% if i %}INC LR1 1 ; {% endif %}LD.LUT {{ i }} CR0 LR1 ;;
{% endfor %}
    SET LR0 CR0 ; SET LR15 CR0 ; SET LR14 CR0 ;;
    SET LR11 CR0 ; SET LR10 CR0 ; SET LR9 CR0 ;;
    INC LR11 128 ; SET LR6 CR0 ;;
    DEC LR6 1 ;;
row:
    {# LR14/LR6 track a flat merge cursor (packed row, lane minus one).
       Restart each output tile at that cursor; commit it after the last tile. #}
    SET LR4 CR0 ; SET LR5 CR0 ; SET LR1 CR0 ;;
    INC LR1 11 ; {{ cyc('LR4', base=cr.w) }} ;;
tile:
    {{ mac('CR1', true, '; SET LR2 LR14 ; SET LR10 LR6') }}
    {{ mac('CR1', extra='; SET LR3 ' ~ cr.in0_d1) }}
input_row:
    {{ ld('LR2', cr.in0) }} ;;
segment:
    SET LR9 LR10 ;;
    INC LR9 {{ in0_d3 }} ;;
lane:
    {{ mac('LR10', extra='; INC LR10 1') }}
    {{ mac('LR10', extra='; BLT.S LR10 LR9 lane') }}
    INC LR10 1 ; DEC LR3 1 ; SET LR9 CR0 ;;
    INC LR9 {{ 2 * in0_d3 }} ;;
    BLT.S LR10 LR9 same_input_row ;;
    SET LR10 CR0 ; INC LR2 1 ;;
    DEC LR10 1 ; BNE LR3 CR0 input_row ;;
    B residual ;;
same_input_row:
    DEC LR10 1 ; BNE LR3 CR0 segment ;;
residual:
    {# Fuse the residual add into the GEMM accumulator before encoding it for layer norm. #}
    {{ ld('LR15', cr.in1) }} ;;
    {{ ve('ADD', cr.qf_in1 ~ '.L') }} ;;
    {{ split('LR1', 3) }}
    INC LR1 1 ; INC LR15 1 ; INC LR5 1 ;;
    BLT.S LR5 {{ cr.tiles }} tile ;;
    SET LR14 LR2 ; SET LR6 LR10 ;;

    SET LR1 CR0 ; SET LR5 CR0 ;;
    INC LR1 11 ; {{ ld('LR1') }} ;;
    MULT.VE LR0 CR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ;;
sum:
{% for i in range(3) %}
    {{ reduce() }} ; INC LR1 1{% if not loop.last %} ; {{ ld('LR1') }}{% else %} ; INC LR5 1{% endif %} ;;
{% endfor %}
    BLT.S LR5 {{ cr.tiles }} sum_next ;;
    B mean ;;
sum_next:
    {{ ld('LR1') }} ; B sum ;;
mean:
    {{ average() }}
    SET LR3 CR1 ;;
    {{ split('LR3', 3, one) }}

    SET LR1 CR0 ; SET LR5 CR0 ;;
    INC LR1 11 ;;
center:
    SET LR2 LR1 ; {{ ld('LR1') }} ;;
{% for i in range(3) %}
    {% if loop.first %}SET LR3 CR1{% else %}INC LR3 1{% endif %} ; LD.MULT R1 LR3 {{ cr.tmp }} ;;
    {{ ve('ADD.FIRST' if loop.first else 'ADD') }} ;;
    {{ ee('SUB', 'LR11') }}{% if not loop.last %} ; INC LR1 1 ; {{ ld('LR1') }}{% endif %} ;;
{% endfor %}
    {{ split('LR2', 3) }}
    INC LR1 1 ; INC LR5 1 ;;
    BLT.S LR5 {{ cr.tiles }} center ;;

    SET LR1 CR0 ; SET LR5 CR0 ;;
    INC LR1 11 ; {{ cyc('LR1') }} ;;
    MULT.VE LR0 CR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ;;
var:
    {# Use hi² + 2 hi lo for variance; retain all three centered pieces for affine. #}
    MULT.RC.VS LR0 0 LR0 {{ full }} {{ q }} ; AGG.SUM LR0 {{ full }} ; INC LR1 1 ; {{ ld('LR1') }} ;;
{% for i in range(2) %}
    MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ q }} ; AGG.SUM LR0 {{ full }}{% if loop.last %} ; INC LR1 2 ; INC LR5 1{% endif %} ;;
{% endfor %}
    BLT.S LR5 {{ cr.tiles }} var_next ;;
    B variance ;;
var_next:
    {{ cyc('LR1') }} ; B var ;;
variance:
    {{ average(true) }}
    SET LR3 CR0 ;;
    INC LR3 4 ; {{ save('LR3', full, 'rsqrt') }} ;;
    INC LR3 1 ;;
    {{ split('LR3', 2) }}
    DEC LR3 2 ; {{ cyc('LR3') }} ;;
    MULT.RC.VS LR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; INC LR3 3 ;;
    {{ split('LR3', 2) }}
    {# Newton correction: seed * (1.5 - 0.5 * variance * seed²). #}
    SET LR2 CR1 ;;
    INC LR2 2 ; {{ cyc('LR2', 'LR11', cr.aff) }} ;;
{% for i in range(2) %}
    SET LR2 CR0 ;;
    INC LR2 {{ 5 + i }} ; {{ ld('LR2') }} ;;
    {{ vv('ADD.FIRST' if loop.first else 'ADD', 'LR11') }} ;;
{% endfor %}
    SET LR2 CR0 ;;
    INC LR2 9 ;;
    {{ split('LR2', 2) }}
    SET LR2 CR0 ;;
    INC LR2 2 ; {{ ld('LR2', cr.aff) }} ;;
    {{ ve('ADD.FIRST') }} ; INC LR2 7 ; {{ ld('LR2') }} ;;
{% for i in range(2) %}
    SET LR3 CR0 ;;
    INC LR3 {{ 7 + i }} ; {{ cyc('LR3', 'LR11') }} ;;
    {{ vv('SUB', 'LR11') }} ; INC LR2 1 ; {{ ld('LR2') }} ;;
    {{ vv('SUB', 'LR11') }} ; DEC LR2 1 ; {{ ld('LR2') }} ;;
{% endfor %}
    {{ split('LR2', 2) }}
    DEC LR2 1 ; {{ ld('LR2') }} ;;
    {{ vv('ADD.FIRST') }} ; INC LR2 1 ; {{ ld('LR2') }} ;;
    {{ vv('ADD') }} ; SET LR2 CR0 ;;
    INC LR2 5 ;;
    {{ split('LR2', 2) }}

    SET LR4 CR0 ; SET LR5 CR0 ; SET LR1 CR0 ;;
    INC LR4 5 ; INC LR1 11 ; SUB LR15 LR15 {{ cr.tiles }} ;;
    SET LR2 CR0 ;;
    INC LR2 5 ; {{ cyc('LR2') }} ;;
    INC LR2 1 ; {{ cyc('LR2', 'LR11') }} ;;
    ADD LR9 LR11 LR11 ;;
    ADD LR10 LR9 LR11 ;;
affine:
{% for i in range(3) %}
    {{ ld('LR4', cr.aff) }} ;;
    {{ vv('ADD.FIRST' if loop.first else 'ADD') }} ;;
    {{ vv('ADD', 'LR11') }} ; INC LR4 1 ;;
{% endfor %}
    SET LR2 CR0 ;;
    INC LR2 7 ;;
    {{ split('LR2', 2) }}
    DEC LR2 1 ; {{ cyc('LR2', 'LR9') }} ;;
    INC LR2 1 ; {{ cyc('LR2', 'LR10') }} ;;
{% for i in range(3) %}
    {{ ld('LR1') }} ;;
    {{ vv('ADD.FIRST' if loop.first else 'ADD', 'LR9') }} ;;
    {{ vv('ADD', 'LR10') }} ; INC LR1 1 ;;
{% endfor %}
{% for i in range(3) %}
    {{ ld('LR4', cr.aff) }} ;;
    {{ ve('ADD') }} ; INC LR4 1 ;;
{% endfor %}
    {{ save('LR15', full, act_out0 | default('identity'), cr.out0, cr.qf_out0 ~ '.L') }} ;;
    INC LR15 1 ; INC LR5 1 ;;
    BLT.S LR5 {{ cr.tiles }} affine ;;

    DEC LR13 1 ; BNE LR13 CR1 row ;;
    HALT ;;
