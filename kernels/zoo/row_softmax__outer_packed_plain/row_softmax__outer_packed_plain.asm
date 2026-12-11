{% set q = cr.qf_in0 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set exp = cr.scratch_qf ~ '.L' %}
{% macro lut(table) %}
    SET LR14 CR0 ;;
    DEC LR14 1 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ table }} LR14 ; INC LR14 1 ;;
{% endfor %}
{% endmacro %}

{% macro lookahead(base,ptr,advance,op,ds,fmt,tag,finish) %}
    LD.MULT R0 {{ ptr }} {{ base }} ; {{ advance }} ; SET LR5 CR0 ;;
    BEQ LR11 CR0 {{ tag }}_single ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ fmt }} ; {{ op }}.FIRST{% if in0_d2 == 1 %} LR0 {{ ds }}{% endif %} ; LD.MULT R0 {{ ptr }} {{ base }} ; {{ advance }} ; INC LR5 2 ; BEQ LR11 CR1 {{ tag }}_last ;;
{{ tag }}_loop:
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ fmt }} ; {{ op }}{% if in0_d2 == 1 %} LR0 {{ ds }}{% endif %} ; LD.MULT R0 {{ ptr }} {{ base }} ; {{ advance }} ; INC LR5 1 ; BLT.S LR5 LR11 {{ tag }}_loop ;;
{{ tag }}_last:
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ fmt }} ; {{ op }}{% if in0_d2 == 1 %} LR0 {{ ds }}{% endif %} ; {{ finish }} ; B {{ tag }}_done ;;
{{ tag }}_single:
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ fmt }} ; {{ op }}.FIRST{% if in0_d2 == 1 %} LR0 {{ ds }}{% endif %} ; {{ finish }} ;;
{{ tag }}_done:
{% endmacro %}

{% macro tile(tag,ds) %}
{{ lut(cr.lut_exp2) }}
    SUB LR4 LR2 {{ cr.step }} ;;
{% if in0_d2 == 1 %}
{{ lookahead(cr.in0,'LR4','ADD LR4 LR4 ' ~ cr.step,'AGG.MAX',ds,q,tag ~ '_max','ACTIVATE.QUANTIZE identity ' ~ ds ~ ' ' ~ q ~ ' ' ~ cr.tmp ~ ' LR0') }}
{% else %}
{{ lookahead(cr.in0,'LR4','ADD LR4 LR4 ' ~ cr.step,'ACC.MAX',ds,q,tag ~ '_max','ACTIVATE.QUANTIZE identity ' ~ ds ~ ' ' ~ q ~ ' ' ~ cr.tmp ~ ' LR0') }}
{% endif %}
    LD.MULT R1 LR0 {{ cr.tmp }} ; SUB LR4 LR2 {{ cr.step }} ; SET LR5 CR0 ;;
    DEC LR5 1 ; SUB LR14 LR9 CR1 ;;
    LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ; ADD LR4 LR4 {{ cr.step }} ; BEQ LR11 CR0 {{ tag }}_exp_last ;;
{% for last in [false,true] %}
{{ tag }}_exp{{ '_last' if last else '' }}:
    MULT.{% if in0_d2 == 1 %}EE{% else %}VE{% endif %} LR13 {{ cr.log2e }} 0 LR0 {{ ds }} {{ q }} ; ACC.SUB.FIRST ;;
    MULT.RC.VE LR0 {{ cr.log2e }} 0 LR0 {{ ds }} {{ q }} ; ACC.ADD ; ACTIVATE.QUANTIZE exp2 {{ ds }} {{ exp }} {{ cr.roots }} LR5 ; INC LR5 1{% if not last %} ; LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ; ADD LR4 LR4 {{ cr.step }} ; BLT.S LR5 LR14 {{ tag }}_exp{% endif %} ;;
{% endfor %}
{{ lut(cr.lut_reciprocal) }}
    SET LR4 CR0 ;;
    DEC LR4 1 ;;
    LD.MULT.CYCLIC LR4 {{ cr.roots }} LR0 ; INC LR4 1 ; SET LR5 CR0 ;;
    BEQ LR11 CR0 {{ tag }}_sum_single ;;
    MULT.RC.VS LR0 0 LR0 {{ ds }} {{ exp }} ; {% if in0_d2 == 1 %}AGG.SUM.FIRST LR0 {{ ds }}{% else %}ACC.ADD.FIRST{% endif %} ; LD.MULT.CYCLIC LR4 {{ cr.roots }} LR0 ; INC LR4 1 ; INC LR5 2 ; BEQ LR11 CR1 {{ tag }}_sum_last ;;
{{ tag }}_sum_loop:
    MULT.RC.VS LR0 0 LR0 {{ ds }} {{ exp }} ; {% if in0_d2 == 1 %}AGG.SUM LR0 {{ ds }}{% else %}ACC.ADD{% endif %} ; LD.MULT.CYCLIC LR4 {{ cr.roots }} LR0 ; INC LR4 1 ; INC LR5 1 ; BLT.S LR5 LR11 {{ tag }}_sum_loop ;;
{{ tag }}_sum_last:
    MULT.RC.VS LR0 0 LR0 {{ ds }} {{ exp }} ; {% if in0_d2 == 1 %}AGG.SUM LR0 {{ ds }}{% else %}ACC.ADD{% endif %} ; ACTIVATE.QUANTIZE reciprocal {% if in0_d2 == 1 %}{{ cr.full }}.L{% else %}{{ ds }}{% endif %} {{ exp }} {{ cr.tmp }} LR0 ; B {{ tag }}_sum_done ;;
{{ tag }}_sum_single:
    MULT.RC.VS LR0 0 LR0 {{ ds }} {{ exp }} ; {% if in0_d2 == 1 %}AGG.SUM.FIRST LR0 {{ ds }}{% else %}ACC.ADD.FIRST{% endif %} ; ACTIVATE.QUANTIZE reciprocal {% if in0_d2 == 1 %}{{ cr.full }}.L{% else %}{{ ds }}{% endif %} {{ exp }} {{ cr.tmp }} LR0 ;;
{{ tag }}_sum_done:
{% if in0_d2 == 1 %}
    LD.MULT R1 LR0 {{ cr.tmp }} ; SET LR4 CR0 ; SUB LR6 LR3 {{ cr.step }} ;;
{% else %}
    LD.MULT.CYCLIC LR0 {{ cr.tmp }} LR0 ; SET LR4 CR0 ; SUB LR6 LR3 {{ cr.step }} ;;
    MULT.RC.VE LR0 {{ cr.correction }} 0 LR0 {{ ds }} {{ exp }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ ds }} {{ exp }} {{ cr.tmp }} LR0 ;;
    LD.MULT R1 LR0 {{ cr.tmp }} ;;
{% endif %}
    DEC LR4 1 ;;
    LD.MULT.CYCLIC LR4 {{ cr.roots }} LR0 ; INC LR4 1 ; BEQ LR11 CR0 {{ tag }}_out_last ;;
{% for last in [false,true] %}
{{ tag }}_out{{ '_last' if last else '' }}:
{% if in0_d2 == 1 %}
    MULT.RC.VE LR0 LR13 0 LR0 {{ ds }} {{ exp }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ ds }} {{ exp }} {{ cr.tmp }} LR1 ;;
    LD.MULT R0 LR1 {{ cr.tmp }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ ds }} {{ exp }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ 'relu' if act_out0 | default('identity') == 'identity' else act_out0 }} {{ ds }} {{ qo }} {{ cr.out0 }} LR6 ; ADD LR6 LR6 {{ cr.step }}{% if not last %} ; LD.MULT.CYCLIC LR4 {{ cr.roots }} LR0 ; INC LR4 1 ; BLT.S LR4 LR9 {{ tag }}_out{% endif %} ;;
{% else %}
    MULT.RC.VS LR0 0 LR0 {{ ds }} {{ exp }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ ds }} {{ exp }} {{ cr.tmp }} LR1 ;;
    LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR0 ;;
    MULT.RC.VV LR0 R1 0 LR0 {{ ds }} {{ exp }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ 'relu' if act_out0 | default('identity') == 'identity' else act_out0 }} {{ ds }} {{ qo }} {{ cr.out0 }} LR6 ; ADD LR6 LR6 {{ cr.step }}{% if not last %} ; LD.MULT.CYCLIC LR4 {{ cr.roots }} LR0 ; INC LR4 1 ; BLT.S LR4 LR9 {{ tag }}_out{% endif %} ;;
{% endif %}
{% endfor %}
{% endmacro %}

    SET LR0 CR0 ; SET LR2 CR0 ; SET LR1 CR1 ;;
    SET LR3 CR0 ; SET LR8 CR0 ; SET LR13 CR0 ;;
    INC LR13 128 ; SUB LR9 LR11 CR1 ;;
channel:
    SET LR7 CR0 ; BEQ LR10 CR0 tail_tile ;;
full_tile:
{{ tile('full', cr.full ~ '.L') }}
    INC LR2 1 ; INC LR3 1 ; INC LR7 1 ;;
    BLT.S LR7 LR10 full_tile ;;
tail_tile:
{{ tile('tail', cr.full ~ '.H') }}
    INC LR2 1 ; INC LR3 1 ;;
    ADD LR8 LR8 {{ cr.K }} ;;
    BLT.S LR8 {{ cr.step }} channel ;;
    ADD LR2 LR2 LR12 ; ADD LR3 LR3 LR12 ; SET LR8 CR0 ;;
    BLT.S LR3 LR15 channel ;;
    HALT ;;
