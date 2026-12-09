{% macro row(count, mask, label) %}
    SET LR1 LR7 ; SET LR3 CR0 ; SET LR4 CR0 ;;
    SET LR11 CR0 ;;
gather_{{ label }}:
    LD.MULT R0 LR1 {{ cr.in0 }} ; INC LR4 1 ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD8 LRD10 7 ; ADD LR1 LR1 {{ cr.source_plane_rows }} ; INC LR3 1 ;;
    ADD LR11 LR11 {{ cr.lane_unit }} ; BGE.S LR4 {{ count }} done_{{ label }} ;;
    BLT.S LR3 {{ cr.out0_d0 }} gather_{{ label }} ;;
    SET LR3 CR0 ; ADD LR7 LR7 {{ cr.row_step }} ;;
    SET LR1 LR7 ; BEQ LR0 LR0 gather_{{ label }} ;;
done_{{ label }}:
    LD.MULT R0 LR2 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ;;
{% endmacro %}
    SET LR8 CR0 ; SET LR9 CR0 ; SET LR10 CR0 ;;
    SET LR12 CR0 ; SET LR5 CR0 ; SET LR2 CR0 ;;
outer:
    SET LR7 LR12 ; SET LR6 CR0 ;;
{% if groups > 1 %}
full:
    {{ row('LR13', 'CR15', 'full') }}
    ADD LR7 LR7 {{ cr.row_step }} ; INC LR6 1 ;;
    BLT.S LR6 LR14 full ;;
{% endif %}
    {{ row(cr.last_count, cr.tail, 'last') }}
    ADD LR9 LR9 {{ cr.lane_unit }} ; INC LR5 1 ;;
    BGE.S LR9 CR0 no_wrap ;;
    ADD LR9 LR9 LR15 ; INC LR12 1 ;;
no_wrap:
    BLT.S LR5 {{ cr.out0_d2 }} outer ;;
    HALT ;;
