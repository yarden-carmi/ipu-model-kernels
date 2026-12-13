{% set chunks = (in0_d3 + 127) // 128 %}
{% set repeats = in0_d0 * in0_d1 * in0_d2 // (in1_d0 * in1_d1) %}
{# Complementary gains keep reciprocal epsilon handling within the NX8
   edge tolerance. The denominator chunk stays resident across repeats. #}
{% macro scale(ds, extra='') %}
    MULT.RC.VE LR0 {{ cr.up }} 0 LR0 {{ ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ ds }}.L {{ cr.qf_in0 }}.L {{ cr.scaled }} LR0{{ extra }} ;;
{% endmacro %}
{% macro product(ds, extra='') %}
    MULT.RC.VV LR7 R0 0 LR0 {{ ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; SET LR6 LR3 ; INC LR3 {{ chunks }} ; ACTIVATE.QUANTIZE identity {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6{{ extra }} ;;
{% endmacro %}
{% macro pair(ds, extra='', advance=false) %}
    {# LOAD reads the previous scaled row before AAQ replaces it. #}
    {{ scale(ds, ' ; LD.MULT R0 LR0 ' ~ cr.scaled ~ (' ; INC LR8 ' ~ chunks if advance else '')) }}
    {{ product(ds, extra) }}
{% endmacro %}
{% macro chunk(ds, tag) %}
    LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 {{ cr.down }} 0 LR0 {{ ds }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_s0 }} {{ ds }}.L {{ cr.qf_in0 }}.L {{ cr.recip }} LR0 ; INC LR1 1 ;;
    LD.MULT.CYCLIC LR0 {{ cr.recip }} LR7 ; SET LR3 LR2 ; SET LR8 LR2 ;;
    LD.MULT.CYCLIC LR8 {{ cr.in0 }} LR0 ; INC LR2 1 ; SET LR4 CR0 ;;
{% set prefetch = ' ; INC LR8 ' ~ chunks ~ ' ; LD.MULT.CYCLIC LR8 ' ~ cr.in0 ~ ' LR0' %}
    {{ scale(ds, prefetch if repeats > 1 else '') }}
{% if repeats > 4 %}
{{ tag }}:
    {{ pair(ds, ' ; LD.MULT.CYCLIC LR8 ' ~ cr.in0 ~ ' LR0 ; INC LR4 1 ; BLT.S LR4 LR13 ' ~ tag, true) }}
{% else %}
{% for i in range(repeats - 2) %}
    {{ pair(ds, ' ; LD.MULT.CYCLIC LR8 ' ~ cr.in0 ~ ' LR0', true) }}
{% endfor %}
{% endif %}
{% if repeats > 1 %}
    {{ pair(ds) }}
{% endif %}
    LD.MULT R0 LR0 {{ cr.scaled }} ;;
    {{ product(ds) }}
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    LD.LUT 0 {{ cr.lut_reciprocal }} LR0 ; SET LR5 CR0 ; SET LR7 CR0 ;;
{% for i in range(1, 5) %}
    INC LR5 1 ; LD.LUT {{ i }} {{ cr.lut_reciprocal }} LR5{% if loop.first %} ; INC LR7 128{% endif %} ;;
{% endfor %}
group:
{% for i in range(chunks) %}
    {{ chunk(cr.tail if loop.last else cr.full, 'repeat_' ~ i) }}
{% endfor %}
    ADD LR2 LR2 {{ cr.group_skip }} ; DEC LR15 1 ; BLT.S LR0 LR15 group ;;
    HALT ;;
