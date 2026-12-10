{% macro segment(n, mask, caller_id) %}
    SET LR11 CR0 ; SET LR12 CR0 ; SET LR13 CR0 ;;
    DEC LR11 1 ;;
    {% if n > 1 %}
    {% for k in range(0, n - 2, 255) %}INC LR13 {{ [255, n - 2 - k]|min }} ;;{% endfor %}
    SET LR14 LR9 ; LD.MULT R0 LR9 {{ cr.in0 }} ;;
segment_{{ caller_id }}:
    MULT.EE LR8 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR11 {{ cr.scalar }}.L ; INC LR11 1 ; LD.MULT R0 LR9 {{ cr.in1 }} ;;
    MULT.EE LR8 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; AGG.SUM LR11 {{ cr.scalar }}.L ; LD.MULT R0 LR14 {{ cr.in0 }} ; ADD LR9 LR9 {{ cr.step }} ; ADD LR14 LR14 {{ cr.step }} ; INC LR12 1 ; BLT.S LR12 LR13 segment_{{ caller_id }} ;;
    {% else %}
    LD.MULT R0 LR9 {{ cr.in0 }} ;;
    {% endif %}
    MULT.EE LR8 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR11 {{ cr.scalar }}.L ; INC LR11 1 ; LD.MULT R0 LR9 {{ cr.in1 }} ;;
    MULT.EE LR8 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; AGG.SUM LR11 {{ cr.scalar }}.L ; ADD LR9 LR9 {{ cr.step }} ;;
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
{% endmacro %}
    SET LR1 CR0 ; SET LR3 CR0 ; SET LR5 CR0 ;;
    SET LR15 CR0 ; DEC LR1 1 ;; INC LR15 127 ;;
batch:
    SET LR6 CR0 ; SET LR7 LR3 ; SET LR8 CR0 ;;
channel:
    SET LR9 LR7 ; SET LR10 CR0 ;;
    {% if out0_d2 // 4 > 0 %}
group:
    {% for s in range((4 * out0_d3 + 127) // 128) %}
    {% set caller_id = 'full_' ~ s %}
    {{ segment([128, 4 * out0_d3 - 128 * s]|min, 'CR15.L' if 4 * out0_d3 - 128 * s >= 128 else cr.tail ~ '.L', caller_id) }}
    {% endfor %}
    INC LR10 1 ; BLT.S LR10 {{ cr.groups }} group ;;
    {% endif %}
    {% if out0_d2 % 4 %}
    {% for s in range(((out0_d2 % 4) * out0_d3 + 127) // 128) %}
    {% set caller_id = 'partial_' ~ s %}
    {{ segment([128, (out0_d2 % 4) * out0_d3 - 128 * s]|min, 'CR15.L' if (out0_d2 % 4) * out0_d3 - 128 * s >= 128 else cr.tail ~ '.H', caller_id) }}
    {% endfor %}
    {% endif %}
    INC LR6 1 ; INC LR8 1 ; BLT.S LR8 LR15 channel_nowrap ;;
    SET LR8 CR0 ; INC LR7 1 ;;
channel_nowrap:
    BLT.S LR6 {{ cr.channels }} channel ;;
    {% if out0_d0 > 1 %}
    ADD LR3 LR3 {{ cr.batch_step }} ; INC LR5 1 ; BLT.S LR5 {{ cr.batches }} batch ;;
    {% endif %}
    HALT ;;
