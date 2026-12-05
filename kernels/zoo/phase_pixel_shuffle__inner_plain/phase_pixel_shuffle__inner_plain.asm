{% macro output_phase(b) %}
    SET LR8 CR0 ; SET LR9 CR0 ; SET LR5 LR4 ;;
    {% if b %}INC LR5 {{ b * in0_d2 }} ;;{% endif %}
y_loop_{{ b }}:
    SET LR10 LR5 ;
    SET LR0 CR0 ; SET LR1 CR0 ;;
    ADDB LRD0 LR7 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    ADDB LRD2 LR9 ;;
    {% for a in range(s) %}
    LD.MULT R0 LR10 {{ cr.in0 }} ;;
    MULT.VE LR11 CR1 0 LR11 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD0 LRD2 7 ;;
    {% if not loop.last %}ADD LR10 LR10 {{ cr.phase_step }} ; ADDBI LRD2 1 ;;{% endif %}
    {% endfor %}
    INC LR5 1 ; INC LR8 1 ; INC LR9 {{ s }} ;;
    BLT.S LR8 {{ cr.last_y }} y_loop_{{ b }} ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ;;
    INC LR6 1 ;;
{% endmacro %}
    SET LR4 CR0 ; SET LR6 CR0 ; SET LR11 CR0 ;;
    SET LR12 CR0 ;;
channel_loop:
    SET LR7 CR0 ;;
x_loop:
    {% for b in range(s) %}{{ output_phase(b) }}{% endfor %}
    INC LR7 1 ; BLT.S LR7 {{ cr.last_x }} x_loop ;;
    ADD LR4 LR4 {{ cr.channel_step }} ; INC LR12 1 ;;
    BLT.S LR12 {{ cr.last_channels }} channel_loop ;;
    HALT ;;
