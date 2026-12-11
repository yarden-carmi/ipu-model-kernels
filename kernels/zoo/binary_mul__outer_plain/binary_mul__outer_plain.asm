{% macro plane(ds, label) %}
    SET LR0 LR5 ; SET LR2 LR5 ; SET LR4 CR0 ;;
    SUB LR2 LR2 {{ cr.step }} ; LD.MULT R0 LR5 {{ cr.in1 }} ;;
    LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR14 ;;
{{ label }}:
    MULT.RC.VV LR14 R0 0 LR14 {{ cr.sixtyfour }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR14 ; ADD LR0 LR0 {{ cr.step }} ; ADD LR2 LR2 {{ cr.step }} ; INC LR4 1 ; BLT.S LR4 {{ cr.pixels }} {{ label }} ;;
{% endmacro %}
    SET LR5 CR0 ; SET LR14 CR0 ;;
{% if in0_d1 > 128 %}
outer:
    {{ plane(cr.sixtyfour, 'pixels_full') }}
    INC LR5 1 ; BLT.S LR5 {{ cr.blocks }} outer ;;
{% endif %}
    {{ plane(cr.lastds, 'pixels_tail') }}
    HALT ;;
