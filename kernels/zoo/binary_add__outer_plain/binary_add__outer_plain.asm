{# Pack the unpacked first operand directly into the accumulator, then add
   the already packed second operand. #}
{% set pack = 128 // out0_d1 %}
{% set width = (out0_d3 + pack - 1) // pack %}
{% set tail_count = out0_d3 - (width - 1) * pack %}
{% macro row(count, mask, label, limit) %}
{% if count > 32 %}
    LD.MULT R0 LR5 {{ cr.in0 }} ; SET LR2 LR10 ; SET LR3 LR11 ;;
    SET LR14 LR10 ; SET LR15 LR11 ; SET LR7 CR1 ;;
    ADDBI LRD2 {{ -(8 - out0_d1) }} ; ADDBI LRD14 {{ -(8 - out0_d1) }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD2 LRD14 {{ 8 - out0_d1 }} ; LD.MULT R0 LR5 {{ cr.in0 }} ; ADD LR5 LR5 {{ cr.height }} ;;
{{ label }}:
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD2 LRD14 {{ 8 - out0_d1 }} ; LD.MULT R0 LR5 {{ cr.in0 }} ; ADD LR5 LR5 {{ cr.height }} ; ADDBI LRD14 {{ out0_d1 }} ; INC LR7 1 ; BLT.S LR7 {{ limit }} {{ label }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD2 LRD14 {{ 8 - out0_d1 }} ; ADDBI LRD14 {{ out0_d1 }} ; ADD LR5 LR5 {{ cr.height }} ;;
{% else %}
{% for slot in range(count) %}
    LD.MULT R0 LR5 {{ cr.in0 }} ; SET LR2 LR10 ; SET LR3 LR11 ;;
    SET LR14 LR10 ; SET LR15 LR11 ; ADD LR5 LR5 {{ cr.height }} ;;
    {% if slot %}ADDBI LRD14 {{ slot * out0_d1 }} ;;{% endif %}
    {% for chunk in range((out0_d1 + 7) // 8) %}
    {% if loop.last and out0_d1 % 8 %}ADDBI LRD2 {{ -(8 - out0_d1 % 8) }} ; ADDBI LRD14 {{ -(8 - out0_d1 % 8) }} ;;{% endif %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD2 LRD14 {{ 8 - ([8, out0_d1 - chunk * 8] | min) }} {% if chunk > 0 %}; ADDBI LRD2 8 ; ADDBI LRD14 8{% endif %} ;;
    {% endfor %}
{% endfor %}
{% endif %}
    LD.MULT R0 LR6 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ;;
    INC LR6 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR6 CR0 ;;
    SET LR9 LR12 ; SET LR4 CR0 ; SET LR13 {{ cr.height }} ;;
groups:
    SET LR5 LR4 ;;
{% if width > 1 %}
    SET LR8 {{ cr.width }} ;;
full_rows:
    {{ row(pack, cr.full ~ '.L', 'pack_loop', cr.pack_limit) }}
    DEC LR8 1 ; BLT.S CR1 LR8 full_rows ;;
{% endif %}
    {{ row(tail_count, cr.tail ~ '.L', 'tail_loop', cr.tail_limit) }}
    DEC LR9 1 ; INC LR4 1 ; DEC LR13 1 ;;
    BNE LR13 CR0 next_group ;;
    SET LR13 {{ cr.height }} ; ADD LR4 LR4 {{ cr.batch_step }} ;;
next_group:
    BLT.S CR0 LR9 groups ;;
    HALT ;;
