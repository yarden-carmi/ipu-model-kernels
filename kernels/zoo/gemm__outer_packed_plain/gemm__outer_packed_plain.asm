{% macro row(label, ds) %}
    SET LR4 LR15 ; SET LR2 LR11 ; SET LR9 {{cr.s0_k}} ;;
    SET LR3 LR5 ; DEC LR4 1 ;;
    INC LR3 1 ;;
    LD.MULT.CYCLIC LR4 {{cr.coeff}} LR0 ; INC LR4 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR4 {{cr.coeff}} LR0 ; INC LR4 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD ; LD.MULT.CYCLIC LR2 {{cr.in0}} LR0 ;;
{{label}}_k:
    LD.MULT R0 LR4 {{cr.coeff}} ; INC LR4 1 ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD ; LD.MULT R0 LR4 {{cr.coeff}} ; INC LR4 1 ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD ; LD.MULT.CYCLIC LR2 {{cr.in0}} LR0 ; ADD LR2 LR2 {{cr.plane}} ; DEC LR9 1 ; BNE LR9 CR1 {{label}}_k ;;
    LD.MULT R0 LR3 {{cr.in1}} ;;
    MULT.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in1}}.L ; ACC.ADD ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{ds}}.L {{cr.qf_out0}}.L {{cr.out0}} LR5 ; INC LR5 1 ; INC LR11 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR10 CR0 ;;
    SET LR6 CR0 ; DEC LR5 1 ;;
batch:
    SET LR15 CR0 ; SET LR8 {{cr.s0_n}} ;;
channel:
    SET LR11 LR10 ; SET LR7 {{cr.plane}} ;;
rows:
    {{row('r', cr.tail if (4 * out0_d2) % 128 else cr.full)}}
    DEC LR7 1 ; BNE LR7 CR1 rows ;;
    ADD LR15 LR15 {{cr.weight_step}} ; DEC LR8 1 ; BNE LR8 CR1 channel ;;
    ADD LR10 LR10 {{cr.input_batch}} ; INC LR6 1 ;;
{% if out0_d0 > 1 %}
    SET LR7 CR0 ; INC LR7 {{out0_d0}} ; BLT.S LR6 LR7 batch ;;
{% endif %}
    HALT ;;
