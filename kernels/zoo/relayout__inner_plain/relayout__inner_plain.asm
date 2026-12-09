{% macro pixels(count, tag, rows, ds, nrows) %}
{% if nrows > 1 %}
    SET LR7 CR0 ; SET LR12 CR0 ; SET LR4 LR15 ; LD.MULT R0 LR15 {{ cr.in0 }} ;;
    INC LR12 {{ count - 1 }} ; DEC LR7 1 ;;
pixel_{{ tag }}:
    MULT.EE LR7 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR0 {{ cr.one }}.L ; SET LR13 CR0 ; ADD LR4 LR4 LR14 ; INC LR7 1 ; LD.MULT R0 LR4 {{ cr.in0 }} ;;
{% if nrows > 2 %}
gather_{{ tag }}:
    MULT.EE LR7 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR13 {{ cr.one }}.L ; ADD LR4 LR4 LR14 ; INC LR13 1 ; LD.MULT R0 LR4 {{ cr.in0 }} ; BLT.S LR13 {{ rows }} gather_{{ tag }} ;;
{% endif %}
    MULT.EE LR7 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR3 {{ cr.one }}.L ; ADD LR8 LR8 {{ cr.blocks }} ; SET LR4 LR15 ; LD.MULT R0 LR15 {{ cr.in0 }} ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR8 ; BLT.S LR7 LR12 pixel_{{ tag }} ;;
{% else %}
    SET LR7 CR0 ; SET LR12 CR0 ;;
    INC LR12 {{ count }} ; DEC LR7 1 ;;
pixel_{{ tag }}:
    SET LR4 LR15 ; SET LR13 CR0 ; INC LR7 1 ; LD.MULT R0 LR15 {{ cr.in0 }} ;;
    MULT.EE LR7 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR13 {{ cr.one }}.L{% if nrows > 1 %} ; ADD LR4 LR4 LR14 ; LD.MULT R0 LR4 {{ cr.in0 }}{% else %} ; ADD LR8 LR8 {{ cr.blocks }} ; DEC LR12 1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR8 ; BLT.S CR1 LR12 pixel_{{ tag }}{% endif %} ;;
{% if nrows > 2 %}
gather_{{ tag }}:
    MULT.EE LR7 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR13 {{ cr.one }}.L ; ADD LR4 LR4 LR14 ; INC LR13 1 ; LD.MULT R0 LR4 {{ cr.in0 }} ; BLT.S LR13 {{ rows }} gather_{{ tag }} ;;
{% endif %}
{% if nrows > 1 %}
    MULT.EE LR7 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR3 {{ cr.one }}.L ; ADD LR8 LR8 {{ cr.blocks }} ; DEC LR12 1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR8 ; BLT.S CR1 LR12 pixel_{{ tag }} ;;
{% endif %}
{% endif %}
{% endmacro %}
{% macro block(rows, ds, tag, nrows) %}
    SET LR15 LR6 ; SET LR8 LR9 ; SET LR11 CR0 ;;
    SET LR3 CR0 ; SUB LR8 LR8 {{ cr.blocks }} ;;
    INC LR3 {{ nrows - 1 }} ;;
{% if in0_d2 == 256 %}
    {{ pixels(128, tag ~ '_chunk0', rows, ds, nrows) }}
    INC LR15 1 ;;
    {{ pixels(128, tag ~ '_chunk1', rows, ds, nrows) }}
{% elif in0_d2 // 128 %}
chunk_{{ tag }}:
    {{ pixels(128, tag ~ '_full', rows, ds, nrows) }}
    INC LR15 1 ; INC LR11 1 ; BLT.S LR11 {{ cr.fullchunks }} chunk_{{ tag }} ;;
{% endif %}
{% if in0_d2 % 128 %}
    {{ pixels(in0_d2 % 128, tag ~ '_tail', rows, ds, nrows) }}
{% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR5 CR0 ;;
    SET LR6 CR0 ; SET LR9 CR0 ;;
batch:
{% if in0_d1 // 128 %}
    SET LR10 CR0 ;;
block_full:
    {{ block('LR2', cr.full, 'full', 128) }}
    ADD LR6 LR6 {{ cr.blockstep }} ; INC LR9 1 ; INC LR10 1 ; BLT.S LR10 {{ cr.fullblocks }} block_full ;;
{% endif %}
{% if in0_d1 % 128 %}
    {{ block(cr.remrows, cr.tail, 'tail', in0_d1 % 128) }}
    SET LR13 CR0 ; INC LR9 1 ;;
    INC LR13 {{ in0_d1 % 128 }} ;;
advance_tail:
    ADD LR6 LR6 LR14 ; DEC LR13 1 ; BLT.S CR1 LR13 advance_tail ;;
{% endif %}
    ADD LR9 LR9 {{ cr.batchstep }} ; INC LR5 1 ; BLT.S LR5 {{ cr.batches }} batch ;;
    HALT ;;
