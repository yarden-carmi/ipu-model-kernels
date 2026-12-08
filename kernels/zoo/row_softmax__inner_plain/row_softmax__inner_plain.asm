{% set qo = cr.qf_out0 ~ '.L' %}
{% set root = cr.scratch_qf ~ '.L' %}
{% set q = cr.qf_in0 ~ '.L' %}
{% set chunks = (n + 127) // 128 %}
{% set full = cr.full ~ '.L' %}
{% set one = cr.full ~ '.H' %}
{% set tail = cr.tail ~ '.L' %}
{% macro lut(table) %}
    SET LR6 CR0 ;;
    DEC LR6 1 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ table }} LR6 ; INC LR6 1 ;;
{% endfor %}
{% endmacro %}
{% macro imm(reg,value) %}
    SET {{ reg }} CR0 ;;
    INC {{ reg }} {{ value }} ;;
{% endmacro %}
{% macro clear() %}
    MULT.VE LR0 CR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ;;
{% endmacro %}
{% macro coefficient(power,count,slot) %}
    LD.MULT R0 LR0 {{ cr.tmp }} ;;
{{ clear() }}
{{ imm('LR6',power) }}
power_{{ slot }}:
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.SUB ; DEC LR6 1 ; BNE LR6 CR1 power_{{ slot }} ;;
{{ imm('LR7',slot) }}
    ACTIVATE.QUANTIZE exp2 {{ full }} {{ q }} {{ cr.tmp }} LR7 ;;
    LD.MULT R0 LR7 {{ cr.tmp }} ;;
{{ clear() }}
{{ imm('LR6',count) }}
count_{{ slot }}:
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD ; DEC LR6 1 ; BNE LR6 CR1 count_{{ slot }} ;;
    ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR7 ;;
{% endmacro %}
    SET LR0 CR0 ;;
{{ lut(cr.lut_exp2) }}
{{ clear() }}
    ACTIVATE.QUANTIZE exp2 {{ full }} {{ q }} {{ cr.tmp }} LR0 ;;
{{ coefficient(5,23,5) }}
{{ coefficient(15,120,6) }}
    LD.MULT R0 LR0 {{ cr.tmp }} ;;
{{ clear() }}
{{ imm('LR6',124) }}
tiny:
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.SUB ; DEC LR6 1 ; BNE LR6 CR1 tiny ;;
{{ imm('LR7',7) }}
    ACTIVATE.QUANTIZE exp2 {{ one }} {{ root }} {{ cr.tmp }} LR7 ;;
{{ imm('LR13',128) }}
    SET LR1 CR0 ; SET LR3 CR0 ; SET LR4 CR0 ;;
row:
    SET LR8 LR1 ;;
{% for i in range(chunks) %}
{% set ds = tail if loop.last else full %}
    LD.MULT R0 LR8 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ q }} ; AGG.MAX{% if loop.first %}.FIRST{% endif %} LR0 {{ ds }} ; INC LR8 1 ;;
{% endfor %}
    ACTIVATE.QUANTIZE identity {{ one }} {{ q }} {{ cr.tmp }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.tmp }} ;;
    MULT.EE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR0 ;;
{{ lut(cr.lut_exp2) }}
    SET LR6 CR0 ; SET LR7 CR0 ;;
    INC LR6 16 ; INC LR7 5 ; LD.MULT R1 LR0 {{ cr.tmp }} ;;
    LD.MULT.CYCLIC LR7 {{ cr.tmp }} LR0 ;;
    INC LR7 1 ;;
    LD.MULT.CYCLIC LR7 {{ cr.tmp }} LR13 ;;
{# Advance the scratch cursor alongside the next input load: neither
   instruction uses the other one's address register. #}
{% macro exponent(ds,first) %}
    LD.MULT R0 LR1 {{ cr.in0 }} {% if not first %}; INC LR6 1{% endif %} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ ds }} {{ q }} ; ACC.ADD.FIRST ; INC LR1 1 ;;
    MULT.RC.VV LR0 R1 0 LR0 {{ ds }} {{ q }} ; ACC.SUB ;;
    MULT.RC.VV LR13 R0 0 LR0 {{ ds }} {{ q }} ; ACC.ADD ;;
    MULT.RC.VV LR13 R1 0 LR0 {{ ds }} {{ q }} ; ACC.SUB ; ACTIVATE.QUANTIZE exp2 {{ ds }} {{ root }} {{ cr.tmp }} LR6 ;;
{% endmacro %}
{% for i in range(chunks) %}
{{ exponent(tail if loop.last else full, loop.first) }}
{% endfor %}
{{ lut(cr.lut_reciprocal) }}
    SET LR6 CR0 ;;
    INC LR6 16 ;;
    MULT.VE LR0 CR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ;;
{% for i in range(chunks) %}
{% set ds = tail if loop.last else full %}
    LD.MULT.CYCLIC LR6 {{ cr.tmp }} LR0 ;;
    MULT.RC.VS LR0 0 LR0 {{ ds }} {{ root }} ; AGG.SUM LR0 {{ ds }} {% if loop.last %}; ACTIVATE.QUANTIZE reciprocal {{ one }} {{ root }} {{ cr.tmp }} LR0{% else %}; INC LR6 1{% endif %} ;;
{% endfor %}
    SET LR6 CR0 ; SET LR7 CR0 ; LD.MULT R1 LR0 {{ cr.tmp }} ;;
    INC LR7 7 ; LD.MULT R0 LR7 {{ cr.tmp }} ;;
    INC LR6 16 ;;
{% macro normalize(ds) %}
    LD.MULT.CYCLIC LR6 {{ cr.tmp }} LR0 ;;
    MULT.RC.VE LR0 LR13 0 LR0 {{ ds }} {{ root }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ ds }} {{ root }} {{ cr.tmp }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.tmp }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ ds }} {{ root }} ; ACC.ADD.FIRST ; LD.MULT R0 LR7 {{ cr.tmp }} ;;
    MULT.EE LR0 CR1 0 LR0 {{ ds }} {{ root }} ; ACC.SUB ; ACTIVATE.QUANTIZE {{ 'relu' if act_out0 | default('identity') == 'identity' else act_out0 }} {{ ds }} {{ qo }} {{ cr.out0 }} LR3 ;;
{% endmacro %}
{% for i in range(chunks) %}
{{ normalize(tail if loop.last else full) }}
    INC LR3 1 ; INC LR6 1 {% if loop.last %}; INC LR4 1{% endif %} ;;
{% endfor %}
    BLT.S LR4 LR15 row ;;
    HALT ;;
