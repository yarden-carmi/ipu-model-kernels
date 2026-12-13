{# Gather the two scalar inputs into each 64-element packed output row. #}
{% macro group(count, mask, label) %}
    SET LR6 CR0 ; SET LR7 CR0 ;;
    INC LR7 {{ count }} ;;
{{ label }}_element:
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.EE LR2 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR6 {{ cr.one }}.L ; LD.MULT R0 LR3 {{ cr.in1 }} ;;
    MULT.EE LR4 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; AGG.SUM LR6 {{ cr.one }}.L ; INC LR2 1 ; ADD LR3 LR3 {{ cr.input_step }} ;;
    INC LR6 1 ; BLT.S LR2 LR15 {{ label }}_no_wrap ;;
    SET LR2 CR0 ; INC LR1 1 ;;
{{ label }}_no_wrap:
    DEC LR7 1 ; BGT.S LR7 CR1 {{ label }}_element ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR8 {{ cr.width }} ;;
    DEC LR5 1 ;;
    SET LR10 CR0 ; SET LR11 CR0 ; SET LR12 CR0 ;;
    SET LR13 CR0 ; SET LR15 CR0 ;;
    INC LR15 128 ;;
column:
    SET LR1 LR10 ; SET LR2 LR11 ; SET LR3 LR12 ;;
    SET LR4 LR13 ; SET LR9 LR14 ;;
{% if out0_d1 // 64 > 0 %}
full_group:
    {{ group(64, cr.mask64 ~ '.L', 'full') }}
    DEC LR9 1 ; BGT.S LR9 CR1 full_group ;;
{% endif %}
{% if out0_d1 % 64 %}
    {{ group(out0_d1 % 64, cr.masktail ~ '.L', 'tail') }}
{% endif %}
    ADD LR10 LR10 {{ cr.height_rows }} ; ADD LR11 LR11 {{ cr.height_tail }} ; INC LR13 1 ;;
    BLT.S LR11 LR15 start0_ok ;;
    DEC LR11 128 ; INC LR10 1 ;;
start0_ok:
    BLT.S LR13 LR15 start1_ok ;;
    SET LR13 CR0 ; INC LR12 1 ;;
start1_ok:
    DEC LR8 1 ; BGT.S LR8 CR1 column ;;
    HALT ;;
