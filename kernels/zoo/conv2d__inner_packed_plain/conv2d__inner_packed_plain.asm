{% set pack = [1, 128 // in0_d3] | max %}
{% set plane = ((in0_d2 + pack - 1) // pack) * ((in0_d3 * pack + 127) // 128) %}
{% macro tap(y,x) %}
{% set tag = y ~ '_' ~ x %}
    SET LR8 LR1 ; SET LR9 LR2 ; SET LR10 CR0 ;;
    SET LR11 CR0 ;;
{% if y %} INC LR8 {{ y }} ;; {% endif %}
{% if x %} INC LR9 {{ x }} ;; {% endif %}
    BLT.S LR8 CR0 skip_{{tag}} ;;
    BLT.S LR9 CR0 skip_{{tag}} ;;
    BGE.S LR8 {{cr.input_hw}}.L skip_{{tag}} ;;
    BGE.S LR9 {{cr.input_hw}}.H skip_{{tag}} ;;
divide_{{tag}}:
    BLT.S LR8 LR0 rem_{{tag}} ;;
    DEC LR8 {{pack}} ; INC LR10 {{(in0_d3 * pack + 127) // 128}} ; B divide_{{tag}} ;;
rem_{{tag}}:
    BEQ LR8 CR0 lane_{{tag}} ;;
    INC LR9 {{in0_d3}} ; DEC LR8 1 ; B rem_{{tag}} ;;
lane_{{tag}}:
    BLT.S LR9 {{cr.full}}.H load_{{tag}} ;;
    DEC LR9 128 ; INC LR10 1 ; B lane_{{tag}} ;;
load_{{tag}}:
    LD.MULT R0 LR10 {{cr.in0}} ;;
    LD.MULT.CYCLIC LR4 {{cr.weights}} LR15 ;;
channels_{{tag}}:
{% if cin > 1 %}
    MULT.RC.VE LR15 LR9 0 LR15 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD ; INC LR4 1 ; ADD LR10 LR10 {{cr.channel_step}} ; LD.MULT.CYCLIC LR4 {{cr.weights}} LR15 ;;
    MULT.RC.VE LR15 LR9 0 LR15 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD ; INC LR4 1 ; INC LR11 1 ; LD.MULT R0 LR10 {{cr.in0}} ;;
    LD.MULT.CYCLIC LR4 {{cr.weights}} LR15 ; BLT.S LR11 {{cr.cinlast}} channels_{{tag}} ;;
{% endif %}
    MULT.RC.VE LR15 LR9 0 LR15 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{cr.weights}} LR15 ;;
    MULT.RC.VE LR15 LR9 0 LR15 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD ; INC LR4 1 ;;
{% if cin % 16 %} INC LR4 {{2 * (16 - cin % 16)}} ;; {% endif %}
    B end_{{tag}} ;;
skip_{{tag}}:
    ADD LR4 LR4 {{cr.panel_tail}}.L ;;
end_{{tag}}:
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR13 CR0 ;;
    INC LR0 {{pack}} ;;
{% if padding %} DEC LR1 {{padding}} ;; {% endif %}
oy:
    SET LR2 CR0 ;;
{% if padding %} DEC LR2 {{padding}} ;; {% endif %}
ox:
    SET LR3 CR0 ; SET LR4 CR0 ;;
block:
    LD.MULT.CYCLIC LR4 {{cr.weights}} LR15 ;;
    MULT.RC.VE LR15 CR1 0 LR15 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{cr.weights}} LR15 ;;
    MULT.RC.VE LR15 CR1 0 LR15 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD ; INC LR4 1 ;;
{% for y in range(kh) %}{% for x in range(kw) %} {{tap(y,x)}} {% endfor %}{% endfor %}
    INC LR3 1 ;;
    BLT.S LR3 {{cr.blocks}} fullstore ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.tail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR13 ;;
    INC LR13 1 ; B advance ;;
fullstore:
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR13 ;;
    INC LR13 1 ; B block ;;
advance:
    INC LR2 {{stride}} ;;
    BLT.S LR2 {{cr.xend}} ox ;;
    INC LR1 {{stride}} ;;
    BLT.S LR1 {{cr.yend}} oy ;;
    HALT ;;
