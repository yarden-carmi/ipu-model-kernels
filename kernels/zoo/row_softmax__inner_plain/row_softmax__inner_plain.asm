{% set q = cr.qf_in0 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set root = cr.root_qf ~ '.L' %}
{% set work = cr.root_qf ~ '.H' %}
{% set ds = cr.full ~ '.L' %}
{% macro lut(table) %}
    SET LR6 CR0 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ table }} LR6 ;;
    {% if not loop.last %}INC LR6 1 ;;{% endif %}
{% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR13 CR0 ;;
    INC LR13 128 ;;
tile:
{{ lut(cr.lut_exp2) }}
    MULT.VE LR0 CR0 0 LR0 {{ ds }} {{ q }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE exp2 {{ ds }} {{ q }} {{ cr.tmp }} LR0 ;;
    SET LR7 CR0 ;;
    INC LR7 3 ;;
    ACTIVATE.QUANTIZE exp2 {{ ds }} {{ work }} {{ cr.tmp }} LR7 ;;
    LD.MULT R0 LR0 {{ cr.tmp }} ; SET LR7 CR0 ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ q }} ; ACC.SUB.FIRST ; INC LR7 2 ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ q }} ; ACC.SUB ; ACTIVATE.QUANTIZE exp2 {{ ds }} {{ q }} {{ cr.tmp }} LR7 ;;
    LD.MULT.CYCLIC LR7 {{ cr.tmp }} LR13 ;;
    MULT.VE LR0 CR0 0 LR0 {{ ds }} {{ q }} ; ACC.ADD.FIRST ; SET LR6 CR0 ;;
    INC LR6 125 ;;
tiny_loop:
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ q }} ; ACC.SUB ; DEC LR6 1 ;;
    BNE LR6 CR0 tiny_loop ;;
    SET LR6 CR0 ;;
    INC LR6 4 ;;
    ACTIVATE.QUANTIZE exp2 {{ ds }} {{ work }} {{ cr.tmp }} LR6 ;;
    ADD LR4 LR1 LR2 ; SET LR5 CR0 ;;
    LD.MULT R0 LR4 {{ cr.in0 }} ;;
    ADD LR4 LR4 {{ cr.stride }} ; INC LR5 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ q }} ; ACC.MAX.FIRST ; BEQ LR5 LR15 max_done ;;
max_loop:
    LD.MULT R0 LR4 {{ cr.in0 }} ;;
    ADD LR4 LR4 {{ cr.stride }} ; INC LR5 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ q }} ; ACC.MAX ; BLT.S LR5 LR15 max_loop ;;
max_done:
    ACTIVATE.QUANTIZE identity {{ ds }} {{ q }} {{ cr.tmp }} LR0 ;;
    LD.MULT R1 LR0 {{ cr.tmp }} ; ADD LR4 LR1 LR2 ; SET LR5 CR0 ;;
exp_loop:
    LD.MULT R0 LR4 {{ cr.in0 }} ;;
    ADD LR4 LR4 {{ cr.stride }} ;;
    MULT.VE LR0 {{ cr.coef }} 0 LR0 {{ ds }} {{ q }} ; ACC.ADD.FIRST ;;
    MULT.VE LR0 {{ cr.coef2 }} 0 LR0 {{ ds }} {{ q }} ; ACC.ADD ;;
    MULT.VE LR13 {{ cr.coef }} 0 LR0 {{ ds }} {{ q }} ; ACC.SUB ;;
    MULT.VE LR13 {{ cr.coef2 }} 0 LR0 {{ ds }} {{ q }} ; ACC.SUB ; SET LR7 LR5 ;;
{% for phase in range(4) %}
    MULT.RC.VE LR13 CR1 0 LR0 {{ ds }} {{ q }} ; ACC.SUB ; ACTIVATE.QUANTIZE exp2 {{ ds }} {{ root }} {{ cr.roots }} LR7 ;;
    {% if not loop.last %}ADD LR7 LR7 LR15 ;;{% endif %}
{% endfor %}
    INC LR5 1 ;;
    BLT.S LR5 LR15 exp_loop ;;
    SET LR5 CR0 ; LD.MULT.CYCLIC LR5 {{ cr.roots }} LR0 ;;
    MULT.VE LR0 CR0 0 LR0 {{ ds }} {{ root }} ; ACC.ADD.FIRST ;;
sum_loop:
    SET LR7 LR5 ;;
{% for phase in range(4) %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ ds }} {{ root }} ; ACC.ADD ;;
    {% if not loop.last %}ADD LR7 LR7 LR15 ;;
    LD.MULT.CYCLIC LR7 {{ cr.roots }} LR0 ;;{% endif %}
{% endfor %}
    INC LR5 1 ;;
    LD.MULT.CYCLIC LR5 {{ cr.roots }} LR0 ; BLT.S LR5 LR15 sum_loop ;;
{{ lut(cr.lut_reciprocal) }}
    SET LR7 CR1 ;;
    ACTIVATE.QUANTIZE identity {{ ds }} {{ work }} {{ cr.tmp }} LR7 ;;
    LD.MULT R0 LR7 {{ cr.tmp }} ; SET LR6 CR0 ;;
    INC LR6 2 ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ work }} ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{ ds }} {{ work }} {{ cr.tmp }} LR6 ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ work }} ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE reciprocal {{ ds }} {{ work }} {{ cr.tmp }} LR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.tmp }} LR13 ;;
    LD.MULT R0 LR7 {{ cr.tmp }} ;;
    MULT.RC.VV LR13 R0 0 LR0 {{ ds }} {{ work }} ; ACC.SUB.FIRST ;;
    LD.MULT R0 LR6 {{ cr.tmp }} ;;
    MULT.RC.VV LR13 R0 0 LR0 {{ ds }} {{ work }} ; ACC.SUB ;;
    SET LR8 CR0 ;;
    INC LR8 3 ;;
    LD.MULT R0 LR8 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ work }} ; ACC.ADD ; ACTIVATE.QUANTIZE identity {{ ds }} {{ work }} {{ cr.tmp }} LR7 ;;
    LD.MULT R0 LR7 {{ cr.tmp }} ;;
    MULT.RC.VV LR13 R0 0 LR0 {{ ds }} {{ work }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ ds }} {{ work }} {{ cr.tmp }} LR7 ;;
    LD.MULT R1 LR0 {{ cr.tmp }} ; SET LR5 CR0 ; ADD LR4 LR1 LR2 ; SET LR9 CR1 ;;
    LD.MULT R0 LR9 {{ cr.tmp }} ;;
    LD.MULT.CYCLIC LR5 {{ cr.roots }} LR0 ;;
out_loop:
    SET LR7 LR5 ;;
{% for phase in range(4) %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ ds }} {{ root }} ; ACC.ADD{% if loop.first %}.FIRST{% endif %}{% if loop.last %} ; ACTIVATE.QUANTIZE identity {{ ds }} {{ work }} {{ cr.tmp }} LR8{% else %} ; ADD LR7 LR7 LR15{% endif %} ;;
    {% if not loop.last %}
    LD.MULT.CYCLIC LR7 {{ cr.roots }} LR0 ;;{% endif %}
{% endfor %}
    LD.MULT R0 LR8 {{ cr.tmp }} ; SET LR6 CR0 ;;
    INC LR6 2 ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ work }} ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{ ds }} {{ work }} {{ cr.tmp }} LR6 ;;
    LD.MULT.CYCLIC LR8 {{ cr.tmp }} LR0 ;;
    LD.MULT R0 LR9 {{ cr.tmp }} ;;
    MULT.RC.VV LR0 R1 0 LR0 {{ ds }} {{ work }} ; ACC.ADD.FIRST ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ ds }} {{ work }} ; ACC.ADD ; LD.MULT.CYCLIC LR6 {{ cr.tmp }} LR13 ;;
    MULT.RC.VV LR13 R1 0 LR0 {{ ds }} {{ work }} ; ACC.ADD ;;
    MULT.RC.VV LR13 R0 0 LR0 {{ ds }} {{ work }} ; ACC.ADD ;;
    SET LR6 CR0 ;;
    INC LR6 4 ;;
    LD.MULT.CYCLIC LR6 {{ cr.tmp }} LR13 ;;
    MULT.RC.VE LR13 CR1 0 LR0 {{ ds }} {{ work }} ; ACC.SUB ;;
    MULT.VE LR0 CR0 0 LR0 {{ ds }} {{ work }} ; ACC.MAX ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ qo }} {{ cr.out0 }} LR4 ;;
    ADD LR4 LR4 {{ cr.stride }} ; INC LR5 1 ;;
    LD.MULT.CYCLIC LR5 {{ cr.roots }} LR0 ; BLT.S LR5 LR15 out_loop ;;
    INC LR2 1 ;;
    BLT.S LR2 {{ cr.stride }} tile ;;
    SET LR2 CR0 ; ADD LR1 LR1 {{ lr.batch }} ; INC LR3 1 ;;
    BLT.S LR3 {{ lr.in0_d0 }} tile ;;
    HALT ;;
