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
    MULT.EE LR7 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR3 {{ cr.one }}.L ; ADD LR8 LR8 {{ cr.blocks }} ; SET LR4 LR15 ; LD.MULT R0 LR15 {{ cr.in0 }} ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR8 ; BLT.S LR7 LR12 pixel_{{ tag }} ;;
{% else %}
    SET LR7 CR0 ; SET LR12 CR0 ;;
    INC LR12 {{ count }} ; DEC LR7 1 ;;
pixel_{{ tag }}:
    SET LR4 LR15 ; SET LR13 CR0 ; INC LR7 1 ; LD.MULT R0 LR15 {{ cr.in0 }} ;;
    MULT.EE LR7 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR13 {{ cr.one }}.L{% if nrows > 1 %} ; ADD LR4 LR4 LR14 ; LD.MULT R0 LR4 {{ cr.in0 }}{% else %} ; ADD LR8 LR8 {{ cr.blocks }} ; DEC LR12 1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR8 ; BLT.S CR1 LR12 pixel_{{ tag }}{% endif %} ;;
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
    SET LR0 CR0 ; SET LR5 CR0 ;;
    SET LR6 CR0 ; SET LR9 CR0 ;;
{% if in0_d1 // 64 %}
group_full:
{% for b in range((64 * in0_d0 + 127) // 128) %}
{% set n = [128, 64 * in0_d0 - 128 * b] | min %}
    {{ block('LR2', cr.full ~ '.L' if n == 128 else cr.tail ~ '.H', 'group_' ~ b, n) }}
    ADD LR6 LR6 {{ cr.batchstep }} ; INC LR9 1 ;;
{% endfor %}
    INC LR5 1 ; BLT.S LR5 {{ cr.fullblocks }} group_full ;;
{% endif %}
{% if in0_d1 % 64 %}
{% set valid = (in0_d1 % 64) * in0_d0 %}
{% for b in range((64 * in0_d0 + 127) // 128) %}
{% set n = [128, [0, valid - 128 * b] | max] | min %}
{% if n > 0 %}
    {{ block('LR2' if n == 128 else cr.remrows, cr.full ~ '.L' if n == 128 else cr.tail ~ '.L', 'last_' ~ b, n) }}
    ADD LR6 LR6 {{ cr.blockstep }} ; INC LR9 1 ;;
{% else %}
    SET LR8 LR9 ; SET LR7 CR0 ; LD.MULT R0 LR6 {{ cr.in0 }} ;;
    SUB LR8 LR8 {{ cr.blocks }} ;;
zero_packed_{{ b }}:
    MULT.EE LR0 CR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR0 {{ cr.one }}.L ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.zero }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR8 ; ADD LR8 LR8 {{ cr.blocks }} ; INC LR7 1 ; BLT.S LR7 LR1 zero_packed_{{ b }} ;;
    INC LR9 1 ;;
{% endif %}
{% endfor %}
{% endif %}
    HALT ;;
