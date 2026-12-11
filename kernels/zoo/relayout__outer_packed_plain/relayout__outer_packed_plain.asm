{# Gather each packed group into the corresponding output channel row. #}
{% macro group(n, tag) %}
    SET LR3 LR8 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    SET LR9 CR0 ; SET LR15 LR10 ; ADDB LRD4 LR10 ;;
    INC LR9 {{ n }} ;;
gather_{{ tag }}:
    LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ;;
    ADDBI LRD6 1 ; DEC LR9 1 ;;
    {% if in0_d0 // 128 %}INC LR3 {{ in0_d0 // 128 }} ;;{% endif %}
    {% if in0_d0 % 128 %}
    INC LR15 {{ in0_d0 % 128 }} ; ADDB LRD4 {{ cr.lane_step }} ;;
    BLT.S LR15 {{ cr.block }} nowrap_{{ tag }} ;;
    SUB LR15 LR15 {{ cr.block }} ; INC LR3 1 ; SET LR4 CR0 ;;
    SET LR5 CR0 ;;
    ADDB LRD4 LR15 ;;
nowrap_{{ tag }}:
    {% endif %}
    BNE LR9 CR0 gather_{{ tag }} ;;
    ADD LR8 LR8 {{ cr.group_rows }} ;;
{% endmacro %}
{% macro gather8(i) %}
    {% if i % (128 // (8 * in0_d0)) == 0 %}
    SET LR4 {{ cr.source_indices }} ; SET LR5 {{ cr.source_indices }} ;;
    ADDBI LRD4 {{ 4 * in0_d0 }} ;;
    SET LR4 {{ cr.source_indices }} ;;
    ADDB LRD4 LR10 ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ;;
    {% elif i %}
    ADDBI LRD4 {{ 8 * in0_d0 }} ;;
    {% endif %}
    {% if i %}ADDBI LRD6 8 ;;{% endif %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 0 ;;
    {% if (i + 1) % (128 // (8 * in0_d0)) == 0 %}INC LR3 1 ;;{% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR10 CR0 ;;
    SET LR11 CR0 ; SET LR13 CR0 ;;
batch:
    SET LR2 LR11 ; SET LR12 CR0 ;;
pixel:
    {% if in0_d0 in [1, 2, 4] and in0_d1 <= 64 %}
    SET LR3 LR2 ; SET LR6 {{ cr.indices_lo }} ; SET LR7 {{ cr.indices_lo }} ;;
    ADDBI LRD6 4 ;;
    SET LR6 {{ cr.indices_lo }} ;;
    {% for i in range((in0_d1 + 7) // 8) %}{{ gather8(i) }}{% endfor %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.lane_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ;;
    {% else %}
    SET LR8 LR2 ; SET LR14 CR0 ;;
    {% if in0_d1 // 128 %}
    INC LR14 {{ in0_d1 // 128 }} ;;
chunk:
    SET LR6 CR0 ; SET LR7 CR0 ;;
    {{ group(64, 'a') }}
    {{ group(64, 'b') }}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ; DEC LR14 1 ;;
    BNE LR14 CR0 chunk ;;
    {% endif %}
    {% if in0_d1 % 128 %}
    SET LR6 CR0 ; SET LR7 CR0 ;;
    {{ group([64, in0_d1 % 128] | min, 'tail_a') }}
    {% if in0_d1 % 128 > 64 %}{{ group(in0_d1 % 64, 'tail_b') }}{% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.lane_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ;;
    {% endif %}
    {% endif %}
    ADD LR2 LR2 {{ cr.pixel_stride }} ; INC LR12 1 ;;
    BLT.S LR12 {{ cr.pixels }} pixel ;;
    INC LR10 1 ; INC LR13 1 ; BLT.S LR10 {{ cr.block }} batch_nowrap ;;
    SET LR10 CR0 ; INC LR11 1 ;;
batch_nowrap:
    BLT.S LR13 {{ cr.batches }} batch ;;
    HALT ;;
