{# Transpose while accumulating individual elements into destination lanes. #}
{% macro block(count, mask, tag) %}
    SET LR5 CR0 ; SET LR6 CR0 ; SET LR7 CR0 ;;
    INC LR7 128 ; SET LR1 LR12 ;;
col_{{ tag }}:
    SET LR2 LR1 ; SET LR3 CR0 ; SET LR8 {{ count }} ;;
row_{{ tag }}:
    LD.MULT R0 LR2 {{ cr.in0 }} ;;
    MULT.EE LR6 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR3 {{ cr.one }}.L ; LD.MULT R1 LR2 {{ cr.in1 }} ;;
    MULT.EE LR7 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in1 }}.L ; AGG.SUM LR3 {{ cr.one }}.L ; ADD LR2 LR2 {{ cr.stride }} ; DEC LR8 1 ;;
    INC LR3 1 ; BGT.S LR8 CR0 row_{{ tag }} ;;
    SET LR2 LR4 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; ADD LR4 LR4 {{ cr.penultimate }} ; INC LR5 1 ;;
    INC LR4 1 ;;
    INC LR6 1 ;;
    INC LR7 1 ;;
    BLT.S LR6 LR15 col_{{ tag }} ;;
    {% if out0_d2 > 128 %}
    SET LR6 CR0 ; SET LR7 CR0 ; INC LR1 1 ;;
    INC LR7 128 ;;
    BLT.S LR5 LR13 col_{{ tag }} ;;
    {% endif %}
{% endmacro %}
    SET LR10 CR0 ; SET LR11 CR0 ; SET LR4 CR0 ;;
    SET LR15 CR0 ;;
    INC LR15 128 ;;
batch:
    SET LR12 LR11 ; SET LR9 CR0 ;;
{% if out0_d1 > 128 %}
fullblock:
    ADD LR4 LR10 LR9 ;;
    {{ block('LR15', cr.tail, 'full') }}
    ADD LR12 LR12 LR13 ; INC LR9 1 ;;
    BLT.S LR9 {{ cr.penultimate }} fullblock ;;
{% endif %}
    ADD LR4 LR10 LR9 ;;
    {{ block(cr.lastcount, cr.lastmask, 'last') }}
    SUB LR10 LR4 LR9 ; ADD LR11 LR11 {{ cr.batchstep }} ;;
    BLT.S LR11 LR14 batch ;;
    HALT ;;
