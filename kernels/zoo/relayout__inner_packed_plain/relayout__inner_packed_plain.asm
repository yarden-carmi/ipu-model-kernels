{# Split the packed plane into padded width rows. #}
{% if in0_d3 == 64 %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR4 CR0 ; SET LR9 CR0 ; DEC LR2 1 ;;
    INC LR9 64 ;;
plane:
    SET LR5 CR0 ;;
{% if in0_d2 // 2 %}
    LD.MULT.CYCLIC LR1 {{cr.in0}} LR0 ;;
pair:
    MULT.RC.VE LR0 CR1 0 LR0 {{cr.full_ds}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.width_last}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ;;
    MULT.RC.VE LR9 CR1 0 LR0 {{cr.full_ds}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.width_last}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ; INC LR1 1 ; INC LR5 1 ; LD.MULT.CYCLIC LR1 {{cr.in0}} LR0 ; BLT.S LR5 {{cr.pairs_minus_one}} pair ;;
{% endif %}
{% if in0_d2 % 2 %}
{% if in0_d2 // 2 == 0 %}
    LD.MULT.CYCLIC LR1 {{cr.in0}} LR0 ;;
{% endif %}
    MULT.RC.VE LR0 CR1 0 LR0 {{cr.full_ds}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.width_last}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ; INC LR1 1 ;;
{% endif %}
    INC LR4 1 ; BLT.S LR4 {{cr.plane_total}} plane ;;
    HALT ;;
{% else %}
{% macro chunk(tag, n, ds) %}
    SET LR7 CR0 ; SET LR8 CR0 ;;
    DEC LR7 1 ; INC LR8 {{ n - 1 }} ;;
element_{{tag}}:
    MULT.EE LR6 CR1 0 LR0 {{cr.full_ds}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR7 {{cr.one_ds}}.L ; INC LR7 1 ;;
    INC LR6 1 ; BLT.S LR6 LR14 input_ready_{{tag}} ;;
    SET LR6 CR0 ; INC LR1 1 ; LD.MULT R0 LR1 {{cr.in0}} ;;
input_ready_{{tag}}:
    BLT.S LR7 LR8 element_{{tag}} ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{ds}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR2 1 ; SET LR4 CR0 ; SET LR15 CR0 ;;
    SET LR14 CR0 ; INC LR15 128 ;;
    INC LR14 127 ;;
plane:
    SET LR5 CR0 ; SET LR6 CR0 ; LD.MULT R0 LR1 {{cr.in0}} ;;
height:
{% if in0_d3 // 128 %}
    SET LR10 CR0 ;;
chunk_full:
    {{ chunk('full', 128, cr.full_ds) }}
    INC LR10 1 ; BLT.S LR10 {{cr.chunks_minus_one}} chunk_full ;;
{% endif %}
{% if in0_d3 % 128 %}
    {{ chunk('tail', in0_d3 % 128, cr.width_last) }}
{% endif %}
    INC LR5 1 ; BLT.S LR5 {{cr.height}} height ;;
{% if (in0_d2 * in0_d3) % 128 %}
    INC LR1 1 ;;
{% endif %}
    INC LR4 1 ; BLT.S LR4 {{cr.plane_total}} plane ;;
    HALT ;;
{% endif %}
