{% macro sequence(phase) %}
{% for h in range(out0_d1) %}
{% for g in range((out0_d3 + 31) // 32) %}
{% set count = [32, out0_d3 - g * 32] | min %}
{% set start = (h * out0_d3 + g * 32) * in0_d0 %}
    SET LR8 {{ cr.indices_lo }} ; SET LR9 {{ cr.indices_hi }} ; SET LR5 LR2 ;;
    SET LR10 {{ cr.indices_lo }} ; SET LR11 {{ cr.indices_hi }} ; INC LR5 {{ start // 128 }} ; LD.MULT R0 LR5 {{ cr.in0 }} ;;
{% for k in range((count * in0_d0 + 7) // 8) %}
{% set pos = start + k * 8 %}
    MULT.VE LR0 {{ cr.coefficient }} 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD8 LRD10 0
    {% if k %}; ADDBI LRD8 {{ -120 if pos % 128 == 0 else 8 }} ; ADDBI LRD10 8 {% else %}; ADDBI LRD8 {{ start % 128 }} {% endif %}
    {% if k + 1 < (count * in0_d0 + 7) // 8 and pos % 128 == 120 %}; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.in0 }} {% endif %}
    {% if k + 1 == (count * in0_d0 + 7) // 8 %}; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.{{ 'H' if count < 32 else 'L' }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 {% endif %};;
{% endfor %}
{% endfor %}
{% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; DEC LR1 1 ;;
sequence_loop:
{{ sequence(0) }}
    ADD LR2 LR2 {{ cr.pair_rows }} ; INC LR3 1 ; BLT.S LR3 {{ cr.pair_limit }} sequence_loop ;;
    HALT ;;
