{% set q = cr.qf_in0 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set root = cr.scratch_qf ~ '.L' %}
{% set work = cr.scratch_qf ~ '.H' %}
{% set full = cr.full ~ '.L' %}
{% set seed = cr.full ~ '.H' %}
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
    LD.MULT R0 LR1 {{ cr.tmp }} ;;
{{ clear() }}
{{ imm('LR6',power-1) }}
power_{{ slot }}:
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ seed }} ; ACC.SUB ; DEC LR6 1 ; BNE LR6 CR0 power_{{ slot }} ;;
{{ imm('LR1',slot) }}
    ACTIVATE.QUANTIZE exp2 {{ full }} {{ seed }} {{ cr.tmp }} LR1 ;;
    LD.MULT R0 LR1 {{ cr.tmp }} ;;
{{ clear() }}
{{ imm('LR6',count-1) }}
count_{{ slot }}:
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ seed }} ; ACC.ADD ; DEC LR6 1 ; BNE LR6 CR0 count_{{ slot }} ;;
    ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR1 ;;
{{ imm('LR1',7) }}
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ;;
{{ lut(cr.lut_exp2) }}
{{ imm('LR13',128) }}
    SET LR12 LR13 ;;
    INC LR12 128 ;;
{{ imm('LR1',7) }}
{{ clear() }}
    ACTIVATE.QUANTIZE exp2 {{ full }} {{ seed }} {{ cr.tmp }} LR1 ;;
{# log2(e)/2 is approximated by 23/32 + 85/32768. The two
   remaining coefficients stagger the root quantizations and refine the reciprocal. #}
{% for p,c,s in [(5,23,5),(15,85,6),(2,1,12),(10,1,13)] %}
{{ coefficient(p,c,s) }}
{% endfor %}
    LD.MULT R0 LR1 {{ cr.tmp }} ;;
{{ imm('LR6',79) }}
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ seed }} ; ACC.SUB.FIRST ;;
floor_loop:
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ seed }} ; ACC.SUB ; DEC LR6 1 ; BNE LR6 CR1 floor_loop ;;
{{ imm('LR1',11) }}
    ACTIVATE.QUANTIZE identity {{ full }} {{ work }} {{ cr.tmp }} LR1 ;;
    SET LR11 LR12 ;;
    INC LR11 128 ;;
    SUB LR10 LR15 CR1 ; SET LR8 {{ cr.K }} ;;
    DEC LR8 1 ;;

{# Keep both parts of the maximum resident across the column stream. #}
{% macro tile(tag,ds) %}
{{ lut(cr.lut_exp2) }}
    SUB LR4 LR2 {{ cr.K }} ; SET LR5 CR0 ;;
    LD.MULT R0 LR4 {{ cr.in0 }} ; ADD LR4 LR4 {{ cr.K }} ; BEQ LR10 CR0 {{ tag }}_max_single ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ q }} ; ACC.MAX.FIRST ; LD.MULT R0 LR4 {{ cr.in0 }} ; ADD LR4 LR4 {{ cr.K }} ; INC LR5 2 ; BEQ LR10 CR1 {{ tag }}_max_last ;;
{{ tag }}_max:
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ q }} ; ACC.MAX ; LD.MULT R0 LR4 {{ cr.in0 }} ; ADD LR4 LR4 {{ cr.K }} ; INC LR5 1 ; BLT.S LR5 LR10 {{ tag }}_max ;;
{{ tag }}_max_last:
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ q }} ; ACC.MAX ; B {{ tag }}_max_done ;;
{{ tag }}_max_single:
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ q }} ; ACC.MAX.FIRST ;;
{{ tag }}_max_done:
    SET LR1 CR1 ; ACTIVATE.QUANTIZE identity {{ ds }} {{ q }} {{ cr.tmp }} LR1 ;;
    LD.MULT R0 LR1 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ q }} ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{ ds }} {{ q }} {{ cr.tmp }} LR0 ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR12 ;;
    LD.MULT.CYCLIC LR0 {{ cr.tmp }} LR13 ;;
{{ imm('LR14',5) }}
    SUB LR4 LR2 {{ cr.K }} ; SET LR5 CR0 ;;
{{ imm('LR1',11) }}
    LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR11 ;;
{{ imm('LR1',12) }}
    LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ; SET LR7 LR14 ; ADD LR4 LR4 {{ cr.K }} ;;
    LD.MULT R1 LR14 {{ cr.tmp }} ; BEQ LR10 CR0 {{ tag }}_exp_last ;;
{% for last in [false,true] %}
{{ tag }}_exp{% if last %}_last{% endif %}:
{% for slot in [5,6] %}
    MULT.RC.VV LR0 R1 0 LR0 {{ ds }} {{ q }} ; ACC.ADD{% if loop.first %}.FIRST{% endif %} ;;
    MULT.RC.VV LR12 R1 0 LR0 {{ ds }} {{ q }} ; ACC.SUB ;;
    MULT.RC.VV LR13 R1 0 LR0 {{ ds }} {{ q }} ; ACC.SUB{% if not loop.last %} ; INC LR7 1 ; LD.MULT R1 LR7 {{ cr.tmp }}{% else %} ; LD.MULT R0 LR1 {{ cr.tmp }}{% endif %} ;;
{% endfor %}
    MULT.RC.VE LR11 CR1 0 LR0 {{ ds }} {{ work }} ; ACC.MAX ; ADD LR6 LR5 LR15 ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ q }} ; ACC.SUB ; ACTIVATE.QUANTIZE exp2 {{ ds }} {{ root }} {{ cr.roots }} LR5 ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ q }} ; ACC.SUB ; ACTIVATE.QUANTIZE exp2 {{ ds }} {{ root }} {{ cr.roots }} LR6 ; INC LR5 1{% if not last %} ; LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ; ADD LR4 LR4 {{ cr.K }}{% endif %} ;;
{% if not last %}
    LD.MULT R1 LR14 {{ cr.tmp }} ; SET LR7 LR14 ; BLT.S LR5 LR10 {{ tag }}_exp ;;
{% endif %}
{% endfor %}
    SET LR5 CR0 ; SET LR6 LR10 ;;
    MULT.VE LR0 CR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR5 {{ cr.roots }} LR0 ;;
{{ tag }}_sum:
{{ weights(ds,tag) }}
    SET LR1 CR1 ;;
    ACTIVATE.QUANTIZE identity {{ ds }} {{ work }} {{ cr.tmp }} LR1 ;;
{{ lut(cr.lut_reciprocal) }}
    ACTIVATE.QUANTIZE reciprocal {{ ds }} {{ work }} {{ cr.tmp }} LR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.tmp }} LR13 ;;
    LD.MULT R0 LR1 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ work }} ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{ ds }} {{ work }} {{ cr.tmp }} LR0 ;;
    LD.MULT R1 LR0 {{ cr.tmp }} ;;
{{ imm('LR1',7) }}
    LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR12 ;;
    MULT.RC.VE LR12 CR1 0 LR0 {{ ds }} {{ seed }} ; ACC.ADD.FIRST ;;
{{ imm('LR1',13) }}
    LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR12 ;;
    MULT.RC.VE LR12 CR1 0 LR0 {{ ds }} {{ q }} ; ACC.ADD ;;
    MULT.RC.VV LR13 R0 0 LR0 {{ ds }} {{ work }} ; ACC.SUB ;;
    MULT.RC.VV LR13 R1 0 LR0 {{ ds }} {{ work }} ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{ ds }} {{ work }} {{ cr.tmp }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.tmp }} ;;
    MULT.RC.VV LR13 R0 0 LR0 {{ ds }} {{ work }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ ds }} {{ work }} {{ cr.tmp }} LR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.tmp }} LR12 ;;
    SUB LR4 LR2 {{ cr.K }} ; SET LR5 CR0 ; SET LR6 LR10 ;;
    LD.MULT.CYCLIC LR5 {{ cr.roots }} LR0 ;;
{{ tag }}_out:
{{ weights(ds,tag,true) }}
    LD.MULT R0 LR0 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ work }} ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{ ds }} {{ work }} {{ cr.tmp }} LR0 ;;
    MULT.RC.VV LR13 R0 0 LR0 {{ ds }} {{ work }} ; ACC.ADD.FIRST ; LD.MULT R1 LR0 {{ cr.tmp }} ;;
    MULT.RC.VV LR13 R1 0 LR0 {{ ds }} {{ work }} ; ACC.ADD ;;
    MULT.RC.VV LR12 R1 0 LR0 {{ ds }} {{ work }} ; ACC.ADD ;;
    MULT.RC.VV LR12 R0 0 LR0 {{ ds }} {{ work }} ; ACC.ADD ; ADD LR4 LR4 {{ cr.K }} ;;
    MULT.VE LR0 CR0 0 LR0 {{ ds }} {{ work }} ; ACC.MAX ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ qo }} {{ cr.out0 }} LR4 ; LD.MULT.CYCLIC LR5 {{ cr.roots }} LR0 ; BLT.S LR5 LR15 {{ tag }}_out ;;
{% endmacro %}
{% macro weights(ds,tag,output=false) %}
    MULT.RC.VS LR0 0 LR0 {{ ds }} {{ root }} ; ACC.ADD{% if output %}.FIRST{% endif %} ; LD.MULT.CYCLIC LR6 {{ cr.roots }} LR0 ; INC LR6 1 ; INC LR5 1 ;;
    MULT.RC.VS LR0 0 LR0 {{ ds }} {{ root }} ; ACC.ADD{% if output %} ; ACTIVATE.QUANTIZE identity {{ ds }} {{ work }} {{ cr.tmp }} LR0{% else %} ; LD.MULT.CYCLIC LR5 {{ cr.roots }} LR0 ; BLT.S LR5 LR15 {{ tag }}_sum{% endif %} ;;
{% endmacro %}
batch:
    SET LR3 CR0 ; BEQ LR8 CR0 tail_tile ;;
full_tile:
{{ tile('full',full) }}
    INC LR2 1 ; INC LR3 1 ;;
    BLT.S LR3 LR8 full_tile ;;
tail_tile:
{{ tile('tail',cr.tail ~ '.L') }}
    INC LR2 1 ;;
    ADD LR2 LR2 {{ cr.gap }} ;;
    BLT.S LR2 {{ cr.M }} batch ;;
    HALT ;;
