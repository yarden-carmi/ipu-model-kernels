{% macro chunk(count, mask, tag) %}
    SET LR6 CR0 ; SET LR7 CR0 ; SET LR8 CR0 ;;
    {% if count > 3 %}INC LR8 {{ count - 3 }} ;;{% endif %}
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
    {% if count > 1 %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; ADD LR2 LR2 {{ cr.width_stride }} ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
    {% if count > 2 %}
    {% if count <= 32 %}
    {% for i in range(count - 2) %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; ADD LR2 LR2 {{ cr.width_stride }} ; ADDBI LRD6 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
    {% endfor %}
    {% else %}
{{ tag }}:
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; ADD LR2 LR2 {{ cr.width_stride }} ; ADDBI LRD6 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; DEC LR8 1 ; BGT.S LR8 CR0 {{ tag }} ;;
    {% endif %}
    {% endif %}
    {% endif %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; ADD LR2 LR2 {{ cr.width_stride }} {% if count > 1 %}; ADDBI LRD6 1{% endif %} ;;
    ACTIVATE.QUANTIZE identity {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR11 CR0 ;;
    DEC LR1 1 ; SET LR12 CR0 ;;
batch:
    SET LR13 CR0 ; SET LR3 LR12 ; SET LR4 CR0 ;;
    SET LR5 CR0 ; SET LR10 CR0 ;;
channel:
    SET LR14 LR3 ; SET LR15 CR0 ;;
    {% if in0_d2 // 2 %}
pair:
    SET LR2 LR14 ; SET LR9 CR0 ;;
    {% if in0_d3 * 2 // 128 %}
pair_full:
    {{ chunk(128, cr.active, 'pair_pixels') }}
    INC LR9 1 {% if in0_d3 * 2 // 128 > 1 %}; BLT.S LR9 {{ cr.full_pair_limit }} pair_full{% endif %} ;;
    {% endif %}
    {% if in0_d3 * 2 % 128 %}{{ chunk(in0_d3 * 2 % 128, cr.pair_tail, 'pair_tail_pixels') }}{% endif %}
    ADD LR14 LR14 {{ cr.pair_stride }} ; INC LR15 1 ; BLT.S LR15 {{ cr.pair_limit }} pair ;;
    {% endif %}
    {% if in0_d2 % 2 %}
    SET LR2 LR14 ;;
    {% if in0_d3 // 128 %}
    SET LR9 CR0 ;;
    {% for i in range(0, in0_d3 // 128 - 1, 255) %}INC LR9 {{ [255, in0_d3 // 128 - 1 - i]|min }} ;;{% endfor %}
single_full:
    {{ chunk(128, cr.active, 'single_full_pixels') }}
    {% if in0_d3 // 128 > 1 %}DEC LR9 1 ; BGT.S LR9 CR0 single_full ;;{% endif %}
    {% endif %}
    {% if in0_d3 % 128 %}{{ chunk(in0_d3 % 128, cr.single_tail, 'single_tail_pixels') }}{% endif %}
    {% set zeros = (in0_d3 * 2 + 127) // 128 - (in0_d3 + 127) // 128 %}
    {% if zeros %}
    SET LR9 CR0 ;;
    {% for i in range(0, zeros - 1, 255) %}INC LR9 {{ [255, zeros - 1 - i]|min }} ;;{% endfor %}
zero_rows:
    ACTIVATE.QUANTIZE identity CR0.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
    {% if zeros > 1 %}DEC LR9 1 ; BGT.S LR9 CR0 zero_rows ;;{% endif %}
    {% endif %}
    {% endif %}
    ADDBI LRD4 1 ; INC LR13 1 ; INC LR10 1 ;;
    {% if in0_d1 > 128 %}
    SET LR8 CR0 ;;
    INC LR8 128 ;;
    BNE LR10 LR8 no_wrap ;;
    SET LR10 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    INC LR3 1 ;;
no_wrap:
    {% endif %}
    BLT.S LR13 {{ cr.channels_limit }} channel ;;
    ADD LR12 LR12 {{ cr.batch_stride }} ; INC LR11 1 ;;
    {% if in0_d0 > 1 %}BLT.S LR11 {{ cr.batches_limit }} batch ;;{% endif %}
    HALT ;;
