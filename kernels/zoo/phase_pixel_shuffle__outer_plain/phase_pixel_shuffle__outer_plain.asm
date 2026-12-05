{# Each output row gathers channels from the phase-interleaved input. #}
    SET LR4 CR0 ; SET LR5 CR0 ; SET LR6 CR0 ;;
batch_y_loop:
    {% for a in range(s) %}
    SET LR7 LR5 ; SET LR8 CR0 ;;
x_loop_{{ a }}:
    {% for b in range(s) %}
    {% if s == 4 and channels <= 128 %}
    SET LR0 LR10 ; SET LR1 LR11 ; SET LR2 LR12 ;;
    SET LR3 LR13 ; SET LR9 LR7 ; ADDBI LRD0 {{ a * s + b }} ;;
    LD.MULT R0 LR9 {{ cr.in0 }} ;;
    {% for chunk in range((channels + 7) // 8) %}
    {% if not loop.last %}
    MULT.VE LR6 CR1 0 LR6 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD0 LRD2 {{ 8 - [8, channels - chunk * 8] | min }} ; LD.MULT R0 LR9 {{ cr.in0 }} ; INC LR9 1 ;;
    ADDBI LRD2 8 ;;
    {% else %}
    MULT.VE LR6 CR1 0 LR6 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD0 LRD2 {{ 8 - [8, channels - chunk * 8] | min }} ;;
    {% endif %}
    {% endfor %}
    ACTIVATE.QUANTIZE identity {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
    INC LR4 1 ;;
    {% else %}
    {% for c in range(channels) %}
    {# One channel per multiply is the general fallback. #}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR9 LR7 ;;
    {% if (c * s * s + a * s + b) // 128 %}INC LR9 {{ (c * s * s + a * s + b) // 128 }} ;;{% endif %}
    LD.MULT R0 LR9 {{ cr.in0 }} ; ADDBI LRD0 {{ (c * s * s + a * s + b) % 128 }} ; ADDBI LRD2 {{ c % 128 }} ;;
    MULT.VE LR6 CR1 0 LR6 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD0 LRD2 7 ;;
    {% if c % 128 == 127 or c == channels - 1 %}
    ACTIVATE.QUANTIZE identity {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
    INC LR4 1 ;;
    {% endif %}
    {% endfor %}
    {% endif %}
    {% endfor %}
    ADD LR7 LR7 {{ cr.blocks }} ; INC LR8 1 ; BLT.S LR8 LR15 x_loop_{{ a }} ;;
    {% endfor %}
    ADD LR5 LR5 {{ cr.ystep }} ; BLT.S LR5 {{ cr.batchend }} batch_y_loop ;;
    HALT ;;
