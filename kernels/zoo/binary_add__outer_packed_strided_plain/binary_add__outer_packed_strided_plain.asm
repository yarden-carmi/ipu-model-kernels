{# Walk in0 in storage order (c, then b, then a). The strided view
   maps this stream to output lanes (a, then b) and outer rows (c). #}
{% macro add_row(label, count, mask) %}
    LD.MULT R1 LR4 {{ cr.in1 }} ; SET LR7 CR0 ; SET LR8 {{ cr.width }}.H ;;
{{ label }}_lane:
    LD.MULT R0 LR1 {{ cr.in0 }} ; INC LR3 1 ;;
    MULT.EE LR2 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR7 {{ cr.one }}.L ;;
    MULT.EE LR8 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in1 }}.L ; AGG.SUM LR7 {{ cr.one }}.L ; ADD LR1 LR1 {{ cr.stride }} ; BNE LR3 {{ cr.in0_d2 }} {{ label }}_next ;;
    SET LR3 CR0 ; INC LR5 1 ;;
    BNE LR5 {{ cr.in0_d1 }} {{ label }}_advance_b ;;
    SET LR5 CR0 ; INC LR6 1 ; INC LR11 1 ;;
    BLT.S LR11 {{ cr.width }}.H {{ label }}_reset_b ;;
    SET LR11 CR0 ; INC LR12 1 ;;
{{ label }}_reset_b:
    SET LR2 LR11 ; SET LR9 LR12 ; SET LR1 LR12 ; B {{ label }}_next ;;
{{ label }}_advance_b:
    ADD LR2 LR2 {{ cr.width }}.L ; ADD LR9 LR9 {{ cr.active }}.H ;;
    BLT.S LR2 {{ cr.width }}.H {{ label }}_no_wrap ;;
    DEC LR2 128 ; INC LR9 1 ;;
{{ label }}_no_wrap:
    SET LR1 LR9 ;;
{{ label }}_next:
    BNE LR7 {{ count }} {{ label }}_lane ; INC LR7 1 ; INC LR8 1 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
    INC LR4 1 ;;
{% endmacro %}
{% if out0_d0 * out0_d1 > 128 %}
    INC LR14 127 ;;
{% endif %}
outer:
{% if out0_d0 * out0_d1 > 128 %}
    SET LR13 {{ cr.full_rows }} ;;
full_row:
    {{ add_row('full', 'LR14', cr.mask ~ '.H') }}
    DEC LR13 1 ;;
    BNE LR13 CR0 full_row ;;
{% endif %}
    {{ add_row('tail', cr.active ~ '.L', cr.mask ~ '.L') }}
    INC LR15 1 ;;
    BLT.S LR15 {{ cr.in0_d2 }} outer ;;
    HALT ;;
