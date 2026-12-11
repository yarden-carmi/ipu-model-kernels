{# Gather height rows into the reader's packed spatial rows. #}
{% set pack = [1, 128 // in0_d3] | max %}
{% macro group(n, label, mask) %}
    {% for chunk in range((in0_d3 + 127) // 128) %}
    {% for h in range(n) %}
    LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; SET LR4 {{ cr.idx_lo }} ; SET LR5 {{ cr.idx_hi }} ; SET LR6 {{ cr.idx_lo }} ;;
    {% if h * in0_d3 % 128 %}SET LR7 {{ cr.idx_hi }} ; ADD LR3 LR3 {{ cr.row_step }} ;;
    ADDBI LRD6 {{ h * in0_d3 % 128 }} ;;{% endif %}
    {% for i in range(([128, in0_d3 - chunk * 128] | min) // 8 + (1 if ([128, in0_d3 - chunk * 128] | min) % 8 else 0)) %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 0 {% if i %}; ADDBI LRD4 8 ; ADDBI LRD6 8{% elif not (h * in0_d3 % 128) %}; SET LR7 {{ cr.idx_hi }} ; ADD LR3 LR3 {{ cr.row_step }}{% endif %} ;;
    {% endfor %}
    {% endfor %}
    ACTIVATE.QUANTIZE identity {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 {% if loop.last %}; INC LR11 1{% endif %} ;;
    {% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR15 CR0 ;;
    SET LR13 CR0 ; DEC LR2 1 ;;
batch:
    SET LR14 CR0 ; SET LR12 LR15 ;;
channel:
    SET LR3 LR12 ; SET LR11 CR0 ;;
    {% if in0_d2 // pack %}
full_group:
    {{ group(pack, 'full', cr.packed_mask) }}
    {% if in0_d2 // pack > 1 %}
    SET LR1 CR0 ;; INC LR1 {{ in0_d2 // pack }} ;;
    BLT.S LR11 LR1 full_group ;;
    {% endif %}
    {% endif %}
    {% if in0_d2 % pack %}
    {{ group(in0_d2 % pack, 'tail', cr.output_tail) }}
    {% endif %}
    INC LR14 1 ; SET LR12 LR3 ;;
    BLT.S LR14 {{ cr.channels_limit }} channel ;;
    ADD LR15 LR15 {{ lr.plane }} ; SET LR1 CR0 ;;
    {# batch counter uses LR13 #}
    INC LR13 1 ;;
    BLT.S LR13 {{ cr.batches_limit }} batch ;;
    HALT ;;
