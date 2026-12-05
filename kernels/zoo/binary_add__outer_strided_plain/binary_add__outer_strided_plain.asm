{% macro row(b, chunk) %}
    SET LR13 CR0 ; SET LR1 CR0 ;;
    INC LR13 {{ b }} ;;
    {% for i in range(b * ((out0_d2 + 127) // 128)) %}ADD LR1 LR1 {{ cr.d1 }} ;;{% endfor %}
    INC LR1 {{ chunk }} ; SET LR0 CR0 ;;
    {% if chunk %}
    SET LR7 CR0 ; SET LR14 CR0 ;;
    {% for i in range(out0_d0) %}ADD LR7 LR7 {{ cr.d1 }} ;;{% endfor %}
    INC LR14 {{ chunk * 128 }} ;;
init_{{ b }}_{{ chunk }}:
    ADD LR13 LR13 LR7 ; DEC LR14 1 ;;
    BNE LR14 CR0 init_{{ b }}_{{ chunk }} ;;
    {% endif %}
row_{{ b }}_{{ chunk }}:
    SET LR5 LR13 ; SET LR4 CR0 ; SET LR6 CR0 ;;
div_{{ b }}_{{ chunk }}:
    BLT.S LR5 {{ cr.d2 }} batch_{{ b }}_{{ chunk }} ;;
    SUB LR5 LR5 {{ cr.d2 }} ; INC LR4 1 ; B div_{{ b }}_{{ chunk }} ;;
batch_{{ b }}_{{ chunk }}:
    BLT.S LR4 {{ cr.d1 }} batch_done_{{ b }}_{{ chunk }} ;;
    SUB LR4 LR4 {{ cr.d1 }} ; ADD LR6 LR6 {{ cr.batch_rows }} ; B batch_{{ b }}_{{ chunk }} ;;
batch_done_{{ b }}_{{ chunk }}:
    SET LR8 CR0 ; SET LR9 CR0 ; SET LR10 CR0 ;;
    SET LR11 CR0 ; SET LR14 CR0 ;;
elem_{{ b }}_{{ chunk }}:
    {% if in0_d1 <= 128 %}
    ADD LR12 LR6 LR5 ; SET LR7 LR4 ; INC LR14 1 ;;
    {% else %}
    SET LR12 LR6 ; SET LR7 LR4 ;;
    {% for i in range((in0_d1 + 127) // 128) %}ADD LR12 LR12 LR5 ;;{% endfor %}
lane_{{ b }}_{{ chunk }}:
    BLT.S LR7 LR2 lane_done_{{ b }}_{{ chunk }} ;;
    DEC LR7 128 ; INC LR12 1 ; B lane_{{ b }}_{{ chunk }} ;;
lane_done_{{ b }}_{{ chunk }}:
    INC LR14 1 ;;
    {% endif %}
    LD.MULT R0 LR12 {{ cr.in0 }} ;;
    MULT.EE LR7 CR1 0 LR15 CR15.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD8 LRD10 7 ;;
    ADD LR11 LR11 {{ cr.dest_inc }} ; ADD LR5 LR5 {{ cr.step_rem }} ; ADD LR4 LR4 {{ cr.step_quot }} ;;
    BLT.S LR5 {{ cr.d2 }} no_carry_{{ b }}_{{ chunk }} ;;
    SUB LR5 LR5 {{ cr.d2 }} ; INC LR4 1 ;;
no_carry_{{ b }}_{{ chunk }}:
    BLT.S LR4 {{ cr.d1 }} carry_done_{{ b }}_{{ chunk }} ;;
    SUB LR4 LR4 {{ cr.d1 }} ; ADD LR6 LR6 {{ cr.batch_rows }} ;;
carry_done_{{ b }}_{{ chunk }}:
    {% if chunk == (out0_d2 - 1) // 128 %}
    BLT.S LR14 LR3 elem_{{ b }}_{{ chunk }} ;;
    {% else %}
    BLT.S LR14 LR2 elem_{{ b }}_{{ chunk }} ;;
    {% endif %}
    LD.MULT R1 LR1 {{ cr.in1 }} ; SET LR7 LR2 ;;
    MULT.VE LR7 CR1 0 LR15 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail ~ '.L' if chunk == (out0_d2 - 1) // 128 else 'CR15.L' }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR13 {{ out0_d0 }} ; INC LR1 {{ (out0_d2 + 127) // 128 }} ; INC LR0 1 ;;
    BLT.S LR0 {{ cr.d1 }} row_{{ b }}_{{ chunk }} ;;
{% endmacro %}
    SET LR15 CR0 ;;
{% for b in range(out0_d0) %}
{% for chunk in range((out0_d2 + 127) // 128) %}
    {{ row(b, chunk) }}
{% endfor %}
{% endfor %}
    HALT ;;
