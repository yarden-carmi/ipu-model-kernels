{# Both weight digits use the same input row; two panels per 128 channels. #}
{% macro panel(tag, count) %}
    SET LR3 CR0 ; SET LR15 CR0 ; LD.MULT R0 LR7 {{ cr.w }} ;;
    DEC LR3 1 ; INC LR15 127 ; INC LR7 1 ; LD.MULT R1 LR7 {{ cr.w }} ;;
    INC LR7 1 ; LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ;;
{{ tag }}:
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR3 1 ; INC LR15 1 ;;
    MULT.RC.VE LR0 LR15 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ; ADD LR4 LR4 {{ cr.pitch }} ; BNE LR3 {{ count }} {{ tag }} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR10 CR0 ;;
    SET LR1 LR12 ; SET LR11 CR0 ;;
    DEC LR10 1 ; INC LR11 128 ; LD.MULT.CYCLIC LR0 {{ cr.w }} LR11 ;;
d0_start:
    SET LR9 {{ cr.nm1 }} ; SET LR6 CR0 ;;
    INC LR6 1 ; SET LR13 CR0 ;;
out_start:
    SET LR7 LR6 ; ADD LR4 LR2 LR13 ; LD.MULT R0 LR7 {{ cr.w }} ;;
    MULT.RC.VE LR11 LR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR7 1 ;;
{% if k // 128 > 0 %}
    SET LR5 {{ cr.Cm1 }} ;;
panel_loop:
    {{ panel('full_loop', 'CR14') }}
    DEC LR5 1 ; BNE LR5 CR0 panel_loop ;;
{% endif %}
{% if k % 128 %}
    {{ panel('remainder_loop', 'CR15') }}
{% endif %}
    BNE LR13 {{ cr.tlast }} out_full ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ; INC LR10 1 ; SET LR13 CR0 ;;
    ADD LR6 LR6 LR8 ; DEC LR9 1 ; BNE LR9 CR0 out_start ;;
    ADD LR2 LR2 LR14 ; DEC LR1 1 ; BNE LR1 CR0 d0_start ;;
    HALT ;;
out_full:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.packed }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ; INC LR10 1 ; INC LR13 1 ; B out_start ;;
