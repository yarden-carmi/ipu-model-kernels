{% set f = cr.config ~ '.L' %}
{% set w = cr.config ~ '.H' %}
{% set wide = cr.mask_last ~ '.H' %}
{% set q = cr.qf_in0 ~ '.L' %}
{% macro lut(t) %}
    DEC LR0 1 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ t }} LR0 ; INC LR0 1 ;;
{% endfor %}
    SET LR0 CR0 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    INC LR3 128 ;;
    INC LR3 128 ;;
    SUB LR13 LR15 CR1 ;;
    SET LR12 CR0 ;;
    INC LR12 128 ;;
    MULT.VE LR0 CR0 0 LR0 {{ f }} {{ q }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ f }} {{ w }} {{ cr.exps }} LR15 ;;
    LD.MULT.CYCLIC LR15 {{ cr.exps }} LR0 ;;
group:
    {{ lut(cr.lut_exp2) }}
    SET LR4 LR2 ; SET LR5 CR1 ; LD.MULT R0 LR2 {{ cr.in0 }} ; BEQ LR13 CR0 max_one ;;
    MULT.VE LR0 CR1 0 LR0 {{ f }} {{ q }} ; ACC.MAX.FIRST ; ADD LR4 LR4 {{ cr.K }} ; LD.MULT R0 LR4 {{ cr.in0 }} ; INC LR5 1 ; BEQ LR13 CR1 max_last ;;
max_more:
    MULT.VE LR0 CR1 0 LR0 {{ f }} {{ q }} ; ACC.MAX ; ADD LR4 LR4 {{ cr.K }} ; LD.MULT R0 LR4 {{ cr.in0 }} ; INC LR5 1 ; BLT.S LR5 LR13 max_more ;;
max_last:
    MULT.VE LR0 CR1 0 LR0 {{ f }} {{ q }} ; ACC.MAX ; B max_ready ;;
max_one:
    MULT.VE LR0 CR1 0 LR0 {{ f }} {{ q }} ; ACC.MAX.FIRST ;;
max_ready:
    ACTIVATE.QUANTIZE relu {{ f }} {{ cr.correction }}.L {{ cr.tmp }} LR1 ; SET LR1 CR1 ; SET LR4 LR2 ; SET LR5 CR0 ;;
    LD.MULT R1 LR1 {{ cr.tmp }} ; DEC LR5 1 ; SET LR10 LR13 ;;
    DEC LR10 2 ;;
    LD.MULT R0 LR4 {{ cr.in0 }} ; BEQ LR13 CR0 exp_last ;;
exp_more:
    MULT.VE LR0 {{ cr.log2e }} 0 LR0 {{ f }} {{ q }} ; ACC.ADD.FIRST ; ADD LR4 LR4 {{ cr.K }} ; LD.MULT R0 LR4 {{ cr.in0 }} ;;
    MULT.VE LR12 {{ cr.log2e }} 0 LR0 {{ f }} {{ cr.correction }}.L ; ACC.SUB ; ACTIVATE.QUANTIZE exp2 {{ f }} {{ w }} {{ cr.exps }} LR5 ; INC LR5 1 ; BLT.S LR5 LR10 exp_more ;;
exp_last:
    MULT.VE LR0 {{ cr.log2e }} 0 LR0 {{ f }} {{ q }} ; ACC.ADD.FIRST ;;
    MULT.VE LR12 {{ cr.log2e }} 0 LR0 {{ f }} {{ cr.correction }}.L ; ACC.SUB ; ACTIVATE.QUANTIZE exp2 {{ f }} {{ w }} {{ cr.exps }} LR5 ; INC LR5 1 ;;
    {{ lut(cr.lut_reciprocal) }}
    LD.MULT.CYCLIC LR0 {{ cr.exps }} LR12 ; SET LR5 CR0 ;;
    MULT.VE LR0 CR0 0 LR0 {{ f }} {{ w }} ; ACC.ADD.FIRST ;;
sum:
    MULT.RC.VS LR12 0 LR0 {{ f }} {{ w }} ; ACC.ADD ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.exps }} LR12 ; BLT.S LR5 LR13 sum ;;
    ACTIVATE.QUANTIZE reciprocal {{ f }} {{ w }} {{ cr.tmp }} LR1 ; SET LR5 CR0 ; SET LR6 LR2 ;;
    LD.MULT R1 LR1 {{ cr.tmp }} ;;
    LD.MULT.CYCLIC LR0 {{ cr.exps }} LR12 ;;
{% for j in range(((in0_d2 + 8) // 9) * 2) %}
    SET LR11 CR0 ;;
{% if j %}    INC LR11 {{ j }} ;;
{% endif %}    BEQ LR2 LR11 norm_{{ j }} ;;
{% endfor %}
{% for j in range(((in0_d2 + 8) // 9) * 2) %}
{% set count = [9, in0_d2 - (j // 2) * 9] | min %}
{% set valid = [128, [0, count * in0_d3 - (j % 2) * 128] | max] | min %}
{% if valid == 128 %}{% set mask = f %}
{% elif count == 9 %}{% set mask = cr.mask_config ~ '.L' %}
{% elif j % 2 == 0 %}{% set mask = cr.mask_config ~ '.H' %}
{% else %}{% set mask = cr.mask_last ~ '.L' %}{% endif %}
norm_{{ j }}:
{% if valid %}
    MULT.RC.VV LR12 R1 0 LR0 {{ f }} {{ w }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ f }} {{ w }} {{ cr.tmp }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.tmp }} ;;
    MULT.RC.VV LR12 R0 0 LR0 {{ f }} {{ w }} ; ACC.ADD.FIRST ; INC LR5 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ f }} {{ w }} ; ACC.SUB ; ACTIVATE.QUANTIZE {{ 'relu' if act_out0 | default('identity') == 'identity' else act_out0 }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ;;
{% else %}
    MULT.VE LR0 CR0 0 LR0 {{ f }} {{ w }} ; ACC.ADD.FIRST ; INC LR5 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ f }} {{ w }} ; ACC.SUB ; ACTIVATE.QUANTIZE relu {{ cr.mask_last }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ;;
{% endif %}
    ADD LR6 LR6 {{ cr.K }} ; LD.MULT.CYCLIC LR5 {{ cr.exps }} LR12 ; BLT.S LR5 LR15 norm_{{ j }} ;;
    B norm_done ;;
{% endfor %}
norm_done:
    INC LR2 1 ;;
    BLT.S LR2 {{ cr.K }} group ;;
    HALT ;;
