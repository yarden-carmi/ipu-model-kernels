{# Gather heads from the producer's lane-major rows into one output row. #}
{% macro gather(sign, offset) %}
    SET LR4 LR0 ; SET LR5 LR3 ; SET LR6 CR0 ;;
    DEC LR6 1 ;;
{% for h in range(out0_d1) %}
{% set row = (h * out0_d3 + offset) // 128 %}
{% set lane = (h * out0_d3 + offset) % 128 %}
{% set prevrow = ((h-1) * out0_d3 + offset) // 128 if h else 0 %}
{% set prevlane = ((h-1) * out0_d3 + offset) % 128 if h else 0 %}
    INC LR4 {{ row - prevrow }} ; {% if lane >= prevlane %}INC LR5 {{ lane - prevlane }}{% else %}DEC LR5 {{ prevlane - lane }}{% endif %} ; LD.MULT R0 LR4 {{ cr.in0 }} ;;
    MULT.EE LR5 {{ sign }} 0 LR7 {{ cr.mask }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR6 {{ cr.mask }}.H ; INC LR6 1 ;;
{% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR7 CR0 ;;
    SET LR2 CR0 ;;
    DEC LR2 1 ;;
position:
    SET LR3 CR0 ;;
negative:
    {{ gather(cr.neg, out0_d3 // 2) }}
    ACTIVATE.QUANTIZE identity {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; INC LR3 1 ; BLT.S LR3 {{ cr.half }} negative ;;
    SET LR3 CR0 ;;
positive:
    {{ gather('CR1', 0) }}
    ACTIVATE.QUANTIZE identity {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; INC LR3 1 ; BLT.S LR3 {{ cr.half }} positive ;;
    ADD LR0 LR0 {{ cr.step }} ; INC LR1 1 ; BLT.S LR1 {{ cr.positions }} position ;;
    HALT ;;
