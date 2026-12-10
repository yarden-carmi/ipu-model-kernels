{# Reshape each source element into its packed four-row destination group. #}
{% macro group(count, tag) %}
    SET LR6 CR0 ; SET LR7 CR0 ; SET LR9 CR0 ;;
    {% for row in range(count) %}
    {% if in0_d3 <= 32 %}
    SET LR4 CR0 ; SET LR5 CR0 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
    INC LR2 1 ;;
    {% for col in range(in0_d3) %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ;;
    ADDBI LRD4 1 ; ADDBI LRD6 1 ;;
    {% if (row * in0_d3 + col + 1) % 128 == 0 %}
    ACTIVATE.QUANTIZE identity {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
    SET LR6 CR0 ; SET LR7 CR0 ;;
    {% endif %}
    {% endfor %}
    {% else %}
    SET LR4 CR0 ; SET LR5 CR0 ; SET LR8 CR0 ;; SET LR10 CR0 ;;
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
{{ tag }}_row_{{ row }}:
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; INC LR9 1 ; INC LR10 1 ; INC LR8 1 ;;
    ADDBI LRD4 1 ; ADDBI LRD6 1 ;;
    BLT.S LR9 {{ cr.full }} {{ tag }}_nostore_{{ row }} ;;
    ACTIVATE.QUANTIZE identity {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
    SET LR6 CR0 ; SET LR7 CR0 ; SET LR9 CR0 ;;
{{ tag }}_nostore_{{ row }}:
    {% if in0_d3 >= 128 %}
    BLT.S LR8 {{ cr.full }} {{ tag }}_nochunk_{{ row }} ;;
    SET LR4 CR0 ; SET LR5 CR0 ; SET LR8 CR0 ;; INC LR2 1 ;;
{{ tag }}_nochunk_{{ row }}:
    {% endif %}
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; BLT.S LR10 {{ cr.group_elements }} {{ tag }}_row_{{ row }} ;;
    {% if in0_d3 % 128 %}
    INC LR2 1 ;;
    {% endif %}
    {% endif %}
    {% endfor %}
    {% if (count * in0_d3) % 128 %}
    ACTIVATE.QUANTIZE identity {{ cr.output_tail if count != 4 else cr.group_mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
    {% endif %}
    {% set padding = ((4 * in0_d3 + 127) // 128) - ((count * in0_d3 + 127) // 128) %}
    {% if padding > 32 %}
    SET LR13 CR0 ;;
{{ tag }}_padding:
    ACTIVATE.QUANTIZE identity {{ cr.zero }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; INC LR13 1 ;;
    BLT.S LR13 {{ cr.padding_count }} {{ tag }}_padding ;;
    {% else %}
    {% for i in range(padding) %}
    ACTIVATE.QUANTIZE identity {{ cr.zero }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
    {% endfor %}
    {% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR1 1 ; SET LR12 CR0 ;;
plane:
    {% if in0_d2 >= 4 %}
    SET LR11 CR0 ;;
groups:
    {{ group(4, 'full') }}
    INC LR11 1 ;; BLT.S LR11 {{ cr.group_total }} groups ;;
    {% endif %}
    {% if in0_d2 % 4 %}
    {{ group(in0_d2 % 4, 'last') }}
    {% endif %}
    INC LR12 1 ;; BLT.S LR12 {{ cr.plane_total }} plane ;;
    HALT ;;
