# Reshape entry 7 uses the high bytes of LR3 (input channel) and LR5
# (pixel within the packed output row). Keep the scale block in R0.
{% macro scatter() -%}
MULT.RC.VV LR0 R0 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD2 LRD4 7
{%- endmacro %}

{% macro output_row(label, count, ds, next) %}
{{ label }}:
    # Prefetch only within the output row; the last pixel shares its word with the store.
    ADD LR6 LR6 {{ cr.blocks }} ; SET LR10 {{ count }} ; LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR0 ; BEQ {{ count }} CR1 {{ label }}_last ;;
    DEC LR10 1 ;;
{{ label }}_pixels:
    {{ scatter() }} ; ADD LR5 LR5 {{ cr.byte_step }} ; ADD LR6 LR6 {{ cr.blocks }} ; DEC LR10 1 ; LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR0 ; BLT.S CR1 LR10 {{ label }}_pixels ;;
{{ label }}_last:
    {{ scatter() }} ; ADD LR5 LR5 {{ cr.byte_step }} ; INC LR8 1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR8 ; B {{ next }} ;;
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR9 CR0 ;;
    SUB LR8 LR0 CR1 ;;
block:
    LD.MULT R0 LR1 {{ cr.in1 }} ; SET LR3 CR0 ;;
channel:
    SUB LR6 LR1 {{ cr.blocks }} ;;
row:
    SUB LR5 LR0 {{ cr.byte_step }} ; BGE.S LR6 {{ cr.tail_start }} tail_row ;;
{{ output_row('full_row', cr.packed, cr.full_ds, 'row') }}
{{ output_row('tail_row', cr.tail, cr.tail_ds, 'channel_done') }}
channel_done:
    INC LR9 1 ; ADD LR3 LR3 {{ cr.byte_step }} ; BEQ LR9 {{ cr.channel_end }} done ;;
    # The encoded source lane becomes negative at the next 128-channel block.
    BGE.S LR3 CR0 channel ;;
    INC LR1 1 ; B block ;;
done:
    HALT ;;
