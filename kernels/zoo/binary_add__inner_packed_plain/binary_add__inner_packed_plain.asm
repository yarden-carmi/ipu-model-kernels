{% macro group(last, pipelined=false, next_plane=false) %}
{% for chunk in range((9 * out0_d3 + 127) // 128) %}
{% set valid = (((out0_d2 - 1) % 9 + 1) if last else 9) * out0_d3 - 128 * chunk %}
{% set mask = cr.n1 if valid <= 0 else (cr.m0 if valid >= 128 else (cr.n0 if last else cr.m1)) %}
{% if not pipelined %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
{% endif %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.m0 }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ; SET LR4 LR1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.m0 }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR1 1 {% if pipelined and (not last or chunk < (9 * out0_d3 + 127) // 128 - 1 or next_plane) %}; LD.MULT R0 LR1 {{ cr.in0 }}{% endif %}{% if next_plane and last and chunk == (9 * out0_d3 + 127) // 128 - 1 %} ; INC LR8 1 ; BLT.S LR8 {{ cr.fast_planes }} plane{% endif %} ;;
{% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR8 CR0 ;;
{% if (out0_d2 + 8) // 9 <= 32 and ((out0_d2 + 8) // 9) * ((9 * out0_d3 + 127) // 128) <= 120 and out0_d0 * out0_d1 > 1 %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
plane:
{% for g in range((out0_d2 + 8) // 9) %}
    {{ group(g == (out0_d2 + 8) // 9 - 1, true, true) }}
{% endfor %}
{% for g in range((out0_d2 + 8) // 9) %}
    {{ group(g == (out0_d2 + 8) // 9 - 1, true) }}
{% endfor %}
    HALT ;;
{% else %}
plane:
{% if (out0_d2 + 8) // 9 <= 32 and ((out0_d2 + 8) // 9) * ((9 * out0_d3 + 127) // 128) <= 240 %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
{% for g in range((out0_d2 + 8) // 9) %}
    {{ group(g == (out0_d2 + 8) // 9 - 1, true) }}
{% endfor %}
{% else %}
    SET LR7 CR1 ;;
group:
    {{ group(false) }}
    INC LR7 1 ; BLT.S LR7 {{ cr.groups }} group ;;
    {{ group(true) }}
{% endif %}
    INC LR8 1 ; BLT.S LR8 {{ cr.planes }} plane ;;
    HALT ;;
{% endif %}
