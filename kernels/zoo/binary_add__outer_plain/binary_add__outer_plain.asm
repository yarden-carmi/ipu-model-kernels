{% macro row(tag, count, mask) %}
    LD.MULT R1 LR1 {{ cr.in1 }} ; SET LR8 CR0 ; SET LR7 {{ count }} ;;
    MULT.VE LR2 CR1 0 LR0 {{ mask }} {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; DEC LR8 1 ;;
{{ tag }}_value:
    LD.MULT R0 LR3 {{ cr.in0 }} ; INC LR8 1 ; DEC LR7 1 ;;
    MULT.EE LR12 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM LR8 {{ cr.one_lane }}.L ; ADD LR3 LR3 {{ cr.col_step }} ; BNE LR7 CR0 {{ tag }}_value ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ;;
{% endmacro %}
    INC LR2 128 ;;
batch:
    SET LR10 LR11 ; SET LR14 {{ cr.height }} ;;
height:
    SET LR3 LR10 ;;
{% if out0_d2 // 128 %}
    SET LR13 {{ cr.full_rows }} ;;
full:
    {{ row('full', 'LR2', 'CR15.L') }}
    DEC LR13 1 ;;
    BNE LR13 CR0 full ;;
{% endif %}
{% if out0_d2 % 128 %}
    {{ row('tail', cr.tail_count, cr.tail ~ '.L') }}
{% endif %}
    ADD LR10 LR10 {{ cr.blocks }} ; DEC LR14 1 ;;
    BNE LR14 CR0 height ;;
    INC LR12 1 ;;
    BLT.S LR12 LR2 batch_next ;;
    SET LR12 CR0 ; INC LR11 1 ;;
batch_next:
    DEC LR15 1 ;;
    BNE LR15 CR0 batch ;;
    HALT ;;
