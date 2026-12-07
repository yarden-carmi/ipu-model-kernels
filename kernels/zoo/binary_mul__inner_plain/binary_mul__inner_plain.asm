{# Read each spatial row once. Walk the reshape lists with byte offsets,
   and forward the final chunk of each packed row directly to the store. #}
{% macro group(n) %}
{% set width = in0_d3 %}
{% set prev = namespace(src=8, dst=8) %}
    SET LR8 {{ cr.bytes0 }} ; SET LR9 {{ cr.bytes1 }} ; SET LR10 {{ cr.bytes0 }} ;;
    SET LR11 {{ cr.bytes1 }} ; LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR0 ; INC LR6 1 ;;
{% for outrow in range((n * width + 127) // 128) %}
{% for r in range(n) %}
{% set a = [r * width, outrow * 128] | max %}
{% set b = [(r + 1) * width, (outrow + 1) * 128] | min %}
{% if b > a %}
{% for j in range((b - a + 7) // 8) %}
{% set end = [a + (j + 1) * 8, b] | min %}
{% set mask = 8 - (end - a - j * 8) %}
{% set src = end - r * width - 8 %}
{% set dst = end - outrow * 128 - 8 %}
    MULT.RC.VE LR0 LR4 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD8 LRD10 {{ mask }} ;
    {% if src != prev.src %}ADDBI LRD8 {{ src - prev.src }} ;{% endif %}
    {% if dst != prev.dst %}ADDBI LRD10 {{ dst - prev.dst }} ;{% endif %}
    {% if end == (r + 1) * width and r + 1 < n %}LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR0 ; INC LR6 1 ;{% endif %}
    {% if end == [(outrow + 1) * 128, n * width] | min %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {% if (outrow + 1) * 128 <= n * width %}CR15.L{% elif n == 9 %}{{ cr.valid }}.L{% else %}{{ cr.tailvalid }}.L{% endif %} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;
    {% endif %} ;;
{% set prev.src = src %}
{% set prev.dst = dst %}
{% endfor %}
{% endif %}
{% endfor %}
{% endfor %}
{% for padrow in range((n * width + 127) // 128, (9 * width + 127) // 128) %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.empty }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
{% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR4 CR0 ;;
    SUB LR1 LR0 CR1 ; SUB LR3 LR0 CR1 ; SUB LR6 LR0 CR1 ;;
    SET LR7 CR0 ;;
    INC LR7 127 ;;
scale:
    LD.MULT R0 LR3 {{ cr.in1 }} ; INC LR3 1 ;;
channel:
{% if in0_d2 // 9 > 0 %}
    SET LR13 CR0 ;;
groups:
    {{ group(9) }}
    INC LR13 1 ; BLT.S LR13 {{ cr.groups }} groups ;;
{% endif %}
{% if in0_d2 % 9 %}
    {{ group(in0_d2 % 9) }}
{% endif %}
    INC LR2 1 ; BEQ LR2 {{ cr.inner_end }} done ;;
    INC.MODP2 LR4 CR1 7 ; BNE LR4 LR7 channel ;;
    B scale ;;
done:
    HALT ;;
