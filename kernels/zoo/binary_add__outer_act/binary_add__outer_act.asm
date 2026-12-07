{# Gather one column from the channel-major input directly into the accumulator. #}
{% macro chunk(c) %}
    SET LR6 LR9 ; SET LR5 {{ cr.byte_start }} ; SET LR7 LR0 ;;
    {% for i in range(0, c * 128 * in1_d2, 255) %}
    INC LR6 {{ [255, c * 128 * in1_d2 - i]|min }} ;;
    {% endfor %}
    LD.MULT.CYCLIC LR6 {{ cr.in1 }} LR0 ;;
gather_{{ c }}:
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.mask }}.L {{ cr.qf_in1 }}.L ; ACC.RESHAPE LRD2 LRD4 7 ; LD.MULT.CYCLIC LR6 {{ cr.in1 }} LR0 ; ADD LR6 LR6 {{ cr.height }} ; ADD LR5 LR5 {{ cr.byte_step }} ; INC LR7 1 ; BLT.S LR7 {{ cr.channels_bound }} gather_{{ c }} ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.mask }}.L {{ cr.qf_in1 }}.L ; ACC.RESHAPE LRD2 LRD4 7 ; ADD LR5 LR5 {{ cr.byte_step }} ;;
    LD.MULT R0 LR8 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.mask }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR8 ;;
    INC LR8 1 ;;
{% endmacro %}
row:
    SET LR3 LR0 ; SET LR10 LR0 ;;
pixel:
    {% for c in range((out0_d1 + 127) // 128) %}
    {{ chunk(c) }}
    {% endfor %}
    ADD LR3 LR3 {{ cr.byte_step }} ; INC LR10 1 ; BLT.S LR10 {{ cr.width_bound }} pixel ;;
    INC LR9 1 ; BLT.S LR9 {{ cr.height_bound }} row ;;
    HALT ;;
