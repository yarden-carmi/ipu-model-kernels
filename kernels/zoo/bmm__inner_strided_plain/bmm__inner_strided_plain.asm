{% set tiles = (s2_n+127)//128 %}
{% set arows = (in0_d2+127)//128 %}
{% set full = cr.full_one ~ '.L' %}
{% set one = cr.full_one ~ '.H' %}
{% set tail = cr.tail_root ~ '.L' %}
{% set root = cr.tail_root ~ '.H' %}
{% set logq = cr.log_qf ~ '.L' %}
{% macro number(reg, value) %}
    SET {{ reg }} CR0 ;;
{% for shift in [28,21,14,7,0] %}
{% if value//(2**(shift+7)) %}
{% for bit in range(7) %}    ADD {{ reg }} {{ reg }} {{ reg }} ;;
{% endfor %}
{% endif %}
{% if (value//(2**shift))%128 %}    INC {{ reg }} {{ (value//(2**shift))%128 }} ;;
{% endif %}
{% endfor %}
{% endmacro %}
{% macro lut(table) %}
    SET LR9 CR0 ;;
    DEC LR9 1 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ table }} LR9 ; INC LR9 1 ;;
{% endfor %}
{% endmacro %}
{% set k = s0_k %}
{% set awrap = [128,in0_d2]|min - k %}
{% set bwrap = [128,in1_d2]|min - k %}
{% macro scan() %}
    SET LR8 CR0 ; LD.MULT.CYCLIC LR0 {{ cr.work }} LR0 ;;
{% for i in range(tiles) %}
    {{ caller(tail if loop.last else full, loop.first, loop.last) }}
{% endfor %}
{% endmacro %}
{% macro next(first=false) %}
    {% if not first %}; INC LR8 1 {% endif %}; LD.MULT.CYCLIC LR8 {{ cr.work }} LR0
{%- endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR5 CR0 ;;
    DEC LR5 1 ;;
    SET LR6 CR0 ; SET LR4 CR0 ;;
    {{ number('LR12',tiles) }}
    SET LR13 LR12 ;;
    SET LR11 LR12 ;;
    INC LR11 1 ; SET LR10 CR0 ;;
    {{ number('LR15',out0_d0*out0_d1) }}
    SET LR2 CR0 ; SET LR14 CR0 ;;
head:
    {{ number('LR7',s0_m) }}
row:
    LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR0 ; SET LR8 CR0 ; SET LR9 LR4 ;;
    MULT.RC.VE LR2 CR1 0 LR0 {{ cr.dot }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.dot }}.L {{ cr.qf_in0 }}.L {{ cr.work }} LR11 ;;
    LD.MULT R0 LR11 {{ cr.work }} ; SET LR10 LR14 ; SET LR12 LR13 ;;
tile:
    INC LR8 1 ; SET LR1 CR0 ;;
    DEC LR1 1 ; BEQ LR8 LR12 tail_dot ;;
{% macro dot_loop(tag, ds, count) %}
{{ tag }}_dot:
    {{ number('LR3',count) }}
    {{ number('LR12',bwrap) }}
{{ tag }}_reduce:
    LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR0 ;;
    MULT.RC.VV LR10 R0 0 LR0 {{ cr.dot }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR1 {{ cr.dot }}.L ; INC LR1 1 ; DEC LR3 1 ; BEQ LR10 LR12 {{ tag }}_wrap ;;
    INC LR10 {{ k }} ; B {{ tag }}_check ;;
{{ tag }}_wrap:
    SET LR10 CR0 ; INC LR9 1 ;;
{{ tag }}_check:
    BNE LR3 CR0 {{ tag }}_reduce ;;
    DEC LR8 1 ; ACTIVATE.QUANTIZE identity {{ ds }} {{ logq }} {{ cr.work }} LR8 ;;
    SET LR12 LR13 ;;
{% endmacro %}
    {{ dot_loop('full',full,128) }}
    INC LR8 1 ; B tile ;;
    {{ dot_loop('tail',tail,(s2_n-1)%128+1) }}
    SET LR3 LR9 ;;
    SET LR12 LR10 ;;
    SET LR1 CR0 ;;
    INC LR1 128 ;;

    {# Reduce a maximum over the rounded logits; overwrite them with
       square roots of exponentials to retain small probabilities. #}
{% call(ds,first,last) scan() %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ ds }} {{ logq }} ; AGG.MAX{% if first %}.FIRST{% endif %} LR0 {{ ds }}{% if last %} ; ACTIVATE.QUANTIZE identity {{ one }} {{ logq }} {{ cr.work }} LR13{% else %} {{ next() }}{% endif %} ;;
{% endcall %}
    {{ lut(cr.lut_exp2) }}
    LD.MULT R1 LR13 {{ cr.work }} ;;
{% call(ds,first,last) scan() %}
    MULT.RC.VE LR0 {{ cr.half_log2e }} 0 LR0 {{ ds }} {{ logq }} ; ACC.ADD.FIRST ;;
    MULT.EE LR1 {{ cr.half_log2e }} 0 LR0 {{ ds }} {{ logq }} ; ACC.SUB ; ACTIVATE.QUANTIZE exp2 {{ ds }} {{ root }} {{ cr.work }} LR8 ;;
{% if not last %}    INC LR8 1 ; LD.MULT.CYCLIC LR8 {{ cr.work }} LR0 ;;
{% endif %}
{% endcall %}
    {{ lut(cr.lut_reciprocal) }}
{% call(ds,first,last) scan() %}
    MULT.RC.VS LR0 0 LR0 {{ ds }} {{ root }} ; AGG.SUM{% if first %}.FIRST{% endif %} LR0 {{ ds }}{% if last %} ; ACTIVATE.QUANTIZE reciprocal {{ one }} {{ root }} {{ cr.work }} LR13{% else %} {{ next() }}{% endif %} ;;
{% endcall %}
    LD.MULT R1 LR13 {{ cr.work }} ;;
{% call(ds,first,last) scan() %}
    MULT.RC.VS LR0 0 LR0 {{ ds }} {{ root }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ ds }} {{ root }} {{ cr.work }} LR8 ;;
    LD.MULT.CYCLIC LR8 {{ cr.work }} LR0 ;;
    MULT.RC.VE LR0 LR1 0 LR0 {{ ds }} {{ root }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1{% if not last %} {{ next() }}{% endif %} ;;
{% endcall %}
    {{ number('LR9',awrap) }}
    BEQ LR2 LR9 query_wrap ;;
    INC LR2 {{ k }} ; B query_next ;;
query_wrap:
    SET LR2 CR0 ; INC LR6 1 ;;
query_next:
    DEC LR7 1 ; BNE LR7 CR1 row ;;
    SET LR4 LR3 ; SET LR14 LR12 ; DEC LR15 1 ; BNE LR15 CR1 head ;;
done:
    HALT ;;
