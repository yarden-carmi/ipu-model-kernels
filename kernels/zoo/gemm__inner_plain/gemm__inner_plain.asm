{% set chunks = (s0_k + 127) // 128 %}
{% macro integer(reg, value) %}
    SET {{reg}} CR0 ;;
{% for bit in range(value.bit_length() - 1, -1, -1) %}
{% if not loop.first %}    ADD {{reg}} {{reg}} {{reg}} ;;{% endif %}
{% if (value // 2**bit) % 2 %}    INC {{reg}} 1 ;;{% endif %}
{% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR5 CR0 ;;
    SET LR8 CR0 ; SET LR10 {{cr.rows}} ; SET LR11 CR0 ;;
    SET LR15 CR0 ;;
{{integer('LR1', 16777216)}}
row:
    SET LR4 CR0 ; SET LR6 {{cr.tiles}} ;;
    DEC LR4 1 ;;
    SET LR9 LR15 ; LD.MULT.CYCLIC LR4 {{cr.w}} LR0 ; INC LR4 1 ;;
tile:
    MULT.VE LR0 CR0 0 LR0 {{cr.full}}.L {{cr.qf_in1}}.L ; ACC.ADD.FIRST ; SET LR12 CR0 ; SET LR14 CR0 ;;
    SUB LR13 LR0 LR1 ;;
    SET LR7 {{cr.width}} ;;
{% if s0_n % 128 %}
    BNE LR6 CR1 residual_start ;;
    SET LR7 CR0 ;;
    INC LR7 {{s0_n % 128}} ;;
{% endif %}
residual_start:
    LD.MULT R0 LR9 {{cr.in1}} ;;
    DEC LR7 1 ;;
    BEQ LR7 CR0 residual_last ;;
    DEC LR7 1 ;;
residual:
    MULT.EE LR11 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in1}}.L ; ACC.RESHAPE LRD0 LRD12 7 ; ADD LR13 LR13 LR1 ; ADD LR9 LR9 {{cr.res_step}} ; INC LR14 1 ; LD.MULT R0 LR9 {{cr.in1}} ; BLT.S LR14 LR7 residual ;;
residual_last:
    MULT.EE LR11 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in1}}.L ; ACC.RESHAPE LRD0 LRD12 7 ; ADD LR13 LR13 LR1 ; ADD LR9 LR9 {{cr.res_step}} ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD ; LD.MULT.CYCLIC LR4 {{cr.w}} LR0 ; INC LR4 1 ; SET LR2 LR8 ;;
{% for c in range(chunks) %}
    LD.MULT R0 LR2 {{cr.in0}} ; SET LR3 CR0 ;;
    DEC LR3 1 ; INC LR2 1 ;;
{% set width = [128, s0_k - c * 128] | min %}
{% if width <= 32 %}
{% for i in range(width) %}
    MULT.RC.VE LR0 LR3 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD ; LD.MULT.CYCLIC LR4 {{cr.w}} LR0 ; INC LR4 1 ; INC LR3 1 ;;
{% endfor %}
{% elif width > 1 %}
    SET LR7 CR0 ;;
    INC LR7 {{width - 2}} ;;
lane_{{c}}:
    MULT.RC.VE LR0 LR3 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD ; LD.MULT.CYCLIC LR4 {{cr.w}} LR0 ; INC LR4 1 ; INC LR3 1 ; BLT.S LR3 LR7 lane_{{c}} ;;
{% endif %}
{% endfor %}
    DEC LR6 1 ;;
    BEQ LR6 CR0 last_tile ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR5 ;;
    INC LR5 1 ; B tile ;;
last_tile:
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.tail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR5 ; SET LR8 LR2 ; DEC LR10 1 ;;
    INC LR5 1 ; ADD LR11 LR11 {{cr.batch_step}} ;;
    BLT.S LR11 {{cr.width}} row_next ;;
    SUB LR11 LR11 {{cr.width}} ; INC LR15 1 ;;
{{integer('LR7', in0_d0 * in0_d1 // 128)}}
    BNE LR15 LR7 row_next ;;
    SET LR15 CR0 ; INC LR11 1 ;;
row_next:
    BNE LR10 CR0 row ;;
    HALT ;;
