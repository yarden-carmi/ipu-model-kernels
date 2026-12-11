{# Unpack the two adjacent lane runs, preserving each channel's rows. #}
{% macro channel(slot, tag) %}
    SET LR3 LR8 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    SET LR6 CR0 ; SET LR7 CR0 ;;
    SET LR9 CR0 ; SET LR10 CR0 ; SET LR11 CR0 ;;
    {% if slot %}
    ADD LR3 LR3 {{ cr.slot_rows }} ; ADDBI LRD4 {{ in0_d1 % 128 }} ;
    INC LR10 {{ in0_d1 % 128 }} ;;
    {% endif %}
    LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ;;
lane_{{ tag }}:
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; INC LR9 1 ; INC LR10 1 ; INC LR11 1 ;;
    ADDBI LRD4 1 ; ADDBI LRD6 1 ; BLT.S LR11 {{ cr.width }} not_last_{{ tag }} ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.lane_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
    B end_{{ tag }} ;;
not_last_{{ tag }}:
    BLT.S LR9 {{ cr.block }} no_store_{{ tag }} ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; SET LR9 CR0 ; SET LR6 CR0 ;;
    SET LR7 CR0 ;;
no_store_{{ tag }}:
    BLT.S LR10 {{ cr.block }} lane_{{ tag }} ;;
    SET LR10 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    INC LR3 1 ;;
    LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ;;
    B lane_{{ tag }} ;;
end_{{ tag }}:
{% endmacro %}
{% macro odd_row(n) %}
    SET LR4 {{ cr.indices_lo }} ; SET LR5 {{ cr.indices_hi }} ; SET LR6 {{ cr.indices_lo }} ;;
    SET LR7 {{ cr.indices_hi }} ; ADDBI LRD4 {{ in0_d1 % 128 }} ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ;;
    {% for i in range(n) %}
    {% set base = (i // 8) * 8 %}
    {% set vector = base + 8 <= n and (in0_d1 % 128 + base) % 128 <= 120 %}
    {% if not vector or i % 8 == 0 %}
    {% if i > 0 and (in0_d1 % 128 + i) % 128 == 0 %}
    INC LR3 1 ; SET LR4 {{ cr.indices_lo }} ; SET LR5 {{ cr.indices_hi }} ;;
    LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ;;
    {% endif %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 {{ 0 if vector else 7 }} ;;
    ADDBI LRD4 {{ 8 if vector else 1 }} ; ADDBI LRD6 {{ 8 if vector else 1 }} ;;
    {% endif %}
    {% endfor %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.lane_tail if n < 128 else cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
    {% if (in0_d1 % 128 + n) >= 128 and (in0_d1 % 128 + n) % 128 == 0 %} INC LR3 1 ;; {% endif %}
{% endmacro %}
{% macro odd_fast() %}
    ADD LR3 LR8 {{ cr.slot_rows }} ; SET LR14 CR0 ;;
    {% if in0_d1 // 128 %}
odd_row_loop:
    {{ odd_row(128) }}
    INC LR14 1 ; BLT.S LR14 {{ cr.slot_rows }} odd_row_loop ;;
    {% endif %}
    {% if in0_d1 % 128 %}{{ odd_row(in0_d1 % 128) }}{% endif %}
{% endmacro %}
{% macro even_fast(tag) %}
    SET LR3 LR8 ; SET LR14 CR0 ;;
    {% if in0_d1 // 128 %}
even_row_{{ tag }}:
    SET LR4 {{ cr.indices_lo }} ; SET LR5 {{ cr.indices_hi }} ; SET LR6 {{ cr.indices_lo }} ;;
    SET LR7 {{ cr.indices_hi }} ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ;;
    {% for i in range(16) %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 0 {% if i %}; ADDBI LRD4 8 ; ADDBI LRD6 8{% endif %} ;;
    {% endfor %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; INC LR3 1 ; INC LR14 1 ;;
    BLT.S LR14 {{ cr.slot_rows }} even_row_{{ tag }} ;;
    {% endif %}
    {% if in0_d1 % 128 %}
    SET LR4 {{ cr.indices_lo }} ; SET LR5 {{ cr.indices_hi }} ; SET LR6 {{ cr.indices_lo }} ;;
    SET LR7 {{ cr.indices_hi }} ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ;;
    {% for i in range((in0_d1 % 128 + 7) // 8) %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 0 {% if i %}; ADDBI LRD4 8 ; ADDBI LRD6 8{% endif %} ;;
    {% endfor %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.lane_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
    {% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR8 CR0 ;;
    SET LR12 CR0 ; SET LR13 CR0 ; DEC LR1 1 ;;
batch:
    SET LR12 CR0 ;;
    {% if in0_d2 // 2 %}
pair:
    {{ even_fast('pair') }}
    {{ channel(1, 'odd') }}
    ADD LR8 LR8 {{ cr.pair_rows }} ; INC LR12 1 ;;
    BLT.S LR12 {{ cr.pairs }} pair ;;
    {% endif %}
    {% if in0_d2 % 2 %}
    {{ even_fast('last') }}
    ADD LR8 LR8 {{ cr.pair_rows }} ;;
    {% endif %}
    INC LR13 1 ;;
    BLT.S LR13 {{ cr.batches }} batch ;;
    HALT ;;
