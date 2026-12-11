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

{# Prime R0, then issue each reduction with the next load. Peel the last
   iteration to avoid fetching beyond the current sequence. #}
{% macro lookahead(base,ptr,advance,op,ds,fmt,tag,finish) %}
    LD.MULT R0 {{ ptr }} {{ base }} ; {{ advance }} ; SET LR5 CR0 ;;
    BEQ LR11 CR0 {{ tag }}_single ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ fmt }} ; {{ op }}.FIRST ; LD.MULT R0 {{ ptr }} {{ base }} ; {{ advance }} ; INC LR5 2 ; BEQ LR11 CR1 {{ tag }}_last ;;
{{ tag }}_loop:
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ fmt }} ; {{ op }} ; LD.MULT R0 {{ ptr }} {{ base }} ; {{ advance }} ; INC LR5 1 ; BLT.S LR5 LR11 {{ tag }}_loop ;;
{{ tag }}_last:
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ fmt }} ; {{ op }} ; {{ finish }} ; B {{ tag }}_done ;;
{{ tag }}_single:
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ fmt }} ; {{ op }}.FIRST ; {{ finish }} ;;
{{ tag }}_done:
{% endmacro %}

{% macro tile(tag,ds) %}
{{ lut(cr.lut_exp2) }}
    SUB LR4 LR2 {{ cr.step }} ;;
{{ lookahead(cr.in0,'LR4','ADD LR4 LR4 ' ~ cr.step,'ACC.MAX',ds,q,tag ~ '_max','ACTIVATE.QUANTIZE identity ' ~ ds ~ ' ' ~ q ~ ' ' ~ cr.tmp ~ ' LR0') }}
    LD.MULT R1 LR0 {{ cr.tmp }} ; SUB LR4 LR2 {{ cr.step }} ; SET LR5 CR0 ;;
    DEC LR5 1 ; SUB LR14 LR9 CR1 ;;
    LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ; ADD LR4 LR4 {{ cr.step }} ; BEQ LR11 CR0 {{ tag }}_exp_last ;;
{% for last in [false,true] %}
{{ tag }}_exp{{ '_last' if last else '' }}:
    {# Subtract in scaled accumulator space; do not quantize x - max. #}
    MULT.VE LR13 {{ cr.log2e }} 0 LR0 {{ ds }} {{ q }} ; ACC.SUB.FIRST ;;
    MULT.RC.VE LR0 {{ cr.log2e }} 0 LR0 {{ ds }} {{ q }} ; ACC.ADD ; ACTIVATE.QUANTIZE exp2 {{ ds }} {{ exp }} {{ cr.roots }} LR5 ; INC LR5 1{% if not last %} ; LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ; ADD LR4 LR4 {{ cr.step }} ; BLT.S LR5 LR14 {{ tag }}_exp{% endif %} ;;
{% endfor %}
{{ lut(cr.lut_reciprocal) }}
    SET LR4 CR0 ;;
    DEC LR4 1 ;;
{{ lookahead(cr.roots,'LR4','INC LR4 1','ACC.ADD',ds,exp,tag ~ '_sum','ACTIVATE.QUANTIZE reciprocal ' ~ ds ~ ' ' ~ exp ~ ' ' ~ cr.tmp ~ ' LR0') }}
    LD.MULT R1 LR0 {{ cr.tmp }} ; SET LR4 CR0 ; SUB LR6 LR3 {{ cr.K }} ;;
    DEC LR4 1 ;;
    LD.MULT.CYCLIC LR4 {{ cr.roots }} LR0 ; INC LR4 1 ; BEQ LR11 CR0 {{ tag }}_out_last ;;
{{ tag }}_out:
    MULT.RC.VV LR0 R1 0 LR0 {{ ds }} {{ exp }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ qo }} {{ cr.out0 }} LR6 ; LD.MULT.CYCLIC LR4 {{ cr.roots }} LR0 ; INC LR4 1 ; ADD LR6 LR6 {{ cr.K }} ; BLT.S LR4 LR9 {{ tag }}_out ;;
{{ tag }}_out_last:
    MULT.RC.VV LR0 R1 0 LR0 {{ ds }} {{ exp }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ qo }} {{ cr.out0 }} LR6 ; ADD LR6 LR6 {{ cr.K }} ;;
{% endmacro %}

    SET LR0 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR8 CR0 ; SET LR13 CR0 ;;
    INC LR13 128 ; SUB LR9 LR11 CR1 ;;
{# LR2 and LR3 name the same logical (batch, channel, lane chunk),
   at item zero, in the two different row orders. #}
channel:
    SET LR7 CR0 ; BEQ LR10 CR0 tail_tile ;;
full_tile:
{{ tile('full', cr.full ~ '.L') }}
    INC LR2 1 ; INC LR3 1 ; INC LR7 1 ;;
    BLT.S LR7 LR10 full_tile ;;
tail_tile:
{{ tile('tail', cr.full ~ '.H') }}
    INC LR2 1 ; INC LR3 1 ;;
    ADD LR3 LR3 LR12 ; ADD LR8 LR8 {{ cr.K }} ;;
    BLT.S LR8 {{ cr.step }} channel ;;
    ADD LR2 LR2 {{ cr.gap }} ; SET LR8 CR0 ; BLT.S LR3 LR15 channel ;;
    HALT ;;
