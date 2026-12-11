{# Input is packed in pairs of rows, with each head holding d3 values. #}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR8 CR0 ;;
    SET LR10 {{cr.rows}} ; SET LR11 CR0 ;;
    INC LR11 126 ;;
row:
    SET LR4 {{cr.minusone}} ; SET LR6 {{cr.tiles}} ;;
    LD.MULT.CYCLIC LR4 {{cr.w}} LR0 ; INC LR4 1 ;;
tile:
    MULT.RC.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR4 {{cr.w}} LR0 ; INC LR4 1 ; SET LR2 LR8 ;;
{% macro chunk(i) %}
    LD.MULT R0 LR2 {{cr.in0}} ; SET LR3 {{cr.minusone}} ;;
lane_{{i}}:
    MULT.RC.VE LR0 LR3 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD ; LD.MULT.CYCLIC LR4 {{cr.w}} LR0 ; INC LR4 1 ; INC LR3 1 ; BLT.S LR3 LR11 lane_{{i}} ;;
    INC LR2 1 ;;
{% endmacro %}
{% for i in range(s0_k // 128) %}
    {{ chunk(i) }}
{% endfor %}
    LD.MULT R0 LR5 {{cr.in1}} ;;
    MULT.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in1}}.L ; ACC.ADD ; DEC LR6 1 ;;
    BEQ LR6 CR0 last ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR5 ;;
    INC LR5 1 ; B tile ;;
last:
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.tail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR5 ;;
    INC LR5 1 ;;
    ADD LR8 LR8 {{cr.heads}} ; DEC LR10 1 ; BNE LR10 CR1 row ;;
done:
    HALT ;;
