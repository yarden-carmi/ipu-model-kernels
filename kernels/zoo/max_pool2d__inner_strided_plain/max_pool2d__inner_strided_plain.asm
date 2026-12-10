{# Both where operands are the same input, so the composed result is identity. #}
SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
row:
{% for chunk in range((out0_d2 + 127) // 128) %}
{% set start = chunk * 128 %}
{% set end = [start + 128, out0_d2] | min %}
{% for g in range(start // in0_d3, (end + in0_d3 - 1) // in0_d3) %}
{% set a = [start, g * in0_d3] | max %}
{% set b = [end, (g + 1) * in0_d3] | min %}
LD.MULT R0 LR1 CR2 ;;
{% set n = b - a %}
{% for j in range((n + 7) // 8) %}
{% set off = [j * 8, n - 8] | min %}
SET LR4 CR9 ; SET LR5 CR10 ; SET LR6 CR9 ;;
SET LR7 CR10 ;;
{% if a - g * in0_d3 + off %}ADDBI LRD4 {{ a - g * in0_d3 + off }} ;;{% endif %}
{% if a - start + off %}ADDBI LRD6 {{ a - start + off }} ;;{% endif %}
MULT.VE LR0 CR1 0 LR0 CR6.L CR4.L ; ACC.RESHAPE LRD4 LRD6 0 ;;
{% endfor %}
{% if b == (g + 1) * in0_d3 %}INC LR1 1 ;;{% endif %}
{% endfor %}
ACTIVATE.QUANTIZE identity CR{{ 6 if end - start == 128 else 7 }}.L CR5.L CR3 LR2 ;;
INC LR2 1 ;;
{% endfor %}
INC LR3 1 ;;
BLT.S LR3 CR8 row ;;
HALT ;;
