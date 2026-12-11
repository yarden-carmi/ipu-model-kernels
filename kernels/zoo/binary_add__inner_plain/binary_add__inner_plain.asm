// Gather a column from the input rows, then add the folded output-layout row.
{% macro block(count, mask) %}
    SET LR5 LR9 ; SET LR4 CR0 ; SET LR6 {{ count }} ;;
    LD.MULT R0 LR5 {{ cr.in0 }} ;;
gather_{{ count | replace('.', '_') }}:
    MULT.EE LR2 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR4 {{ cr.one }}.L ; ADD LR5 LR5 {{ cr.in_stride }} ;;
    INC LR4 1 ; DEC LR6 1 ;;
    LD.MULT R0 LR5 {{ cr.in0 }} ; BNE LR6 CR0 gather_{{ count | replace('.', '_') }} ;;
    LD.MULT R0 LR3 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.masks }}.H {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.masks }}.{{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    INC LR3 1 ;;
{% endmacro %}
    SET LR10 LR13 ;;
batch:
    SET LR11 LR14 ; SET LR8 CR0 ; SET LR2 CR0 ;;
column:
    ADD LR9 LR7 LR8 ;;
    {% if out0_d1 > 128 %}
    SET LR12 {{ cr.full_blocks }} ;;
blocks:
    {{ block(cr.full_count, 'H') }}
    ADD LR9 LR9 {{ cr.block_stride }} ; DEC LR12 1 ;;
    BNE LR12 CR0 blocks ;;
    {% endif %}
    {{ block(cr.last_count, 'L') }}
    INC LR2 1 ;;
    BLT.S LR2 {{ cr.full_count }} next_column ;;
    SET LR2 CR0 ; INC LR8 1 ;;
next_column:
    DEC LR11 1 ;;
    BNE LR11 CR0 column ;;
    ADD LR7 LR7 {{ cr.batch_stride }} ; DEC LR10 1 ;;
    BNE LR10 CR0 batch ;;
    HALT ;;
