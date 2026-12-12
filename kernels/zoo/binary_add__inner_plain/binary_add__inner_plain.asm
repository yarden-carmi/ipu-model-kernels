{# Gather both input scalars directly into each 64-item packed output row. #}
{% macro column(name) %}
    ADD LR5 LR8 LR9 ; SET LR6 CR0 ; LD.MULT R0 LR5 {{ cr.in0 }} ;;
{{ name }}_row:
    LD.MULT R1 LR5 {{ cr.in1 }} ; MULT.EE LR2 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR4 {{ cr.one }}.L ;;
    MULT.EE LR3 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in1 }}.L ; AGG.SUM LR4 {{ cr.one }}.L ; ADD LR5 LR5 {{ cr.chunks }} ; BNE LR4 LR13 {{ name }}_next ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.one }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; SET LR4 LR14 ;;
{{ name }}_next:
    INC LR4 1 ; INC LR6 1 ; LD.MULT R0 LR5 {{ cr.in0 }} ; BLT.S LR6 {{ cr.rows_end }} {{ name }}_row ;;
    INC LR2 1 ; INC LR3 1 ; INC LR7 1 ; BLT.S LR2 LR10 {{ name }}_nowrap ;;
    SET LR2 CR0 ; SET LR3 LR11 ; INC LR9 1 ;;
{{ name }}_nowrap:
{% endmacro %}
    INC LR10 127 ; INC LR11 128 ; INC LR13 127 ;;
    DEC LR1 1 ; DEC LR14 1 ;;
batch:
    SET LR2 CR0 ; SET LR3 LR11 ; SET LR7 CR0 ;;
    SET LR9 CR0 ; SET LR4 CR0 ;;
pair:
    {{ column('first') }}
{% if out0_d2 % 2 %}
    BLT.S LR7 {{ cr.cols_end }} second_column ;;
{% if out0_d1 % 128 %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail_single }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; SET LR4 CR0 ;;
{% endif %}
    B batch_end ;;
second_column:
{% endif %}
    {{ column('second') }}
{% if (2 * out0_d1) % 128 %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail_pair }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; SET LR4 CR0 ;;
{% endif %}
    BLE.S LR7 {{ cr.cols_end }} pair ;;
batch_end:
    ADD LR8 LR8 {{ cr.batch_step }} ; INC LR12 1 ; BLT.S LR12 {{ cr.batches_end }} batch ;;
    HALT ;;
