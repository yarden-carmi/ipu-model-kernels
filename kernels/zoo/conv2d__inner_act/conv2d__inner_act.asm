{% set pitch = (in0_d3 + 127) // 128 %}
{% set blocks = (out0_d3 + 127) // 128 %}
{% set q = cr.qf_in0 ~ '.L' %}
{% set full = cr.full ~ '.L' %}
{% macro off(reg, n) %}
{% for i in range(0, n, 255) %} INC {{ reg }} {{ [255, n-i] | min }} ;; {% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    SET LR9 CR0 ; SET LR10 CR0 ; SET LR11 CR0 ;;
    SET LR12 CR0 ;;
    INC LR9 128 ; INC LR11 1 ; INC LR12 2 ;;
output_channel:
    SET LR2 CR0 ; SET LR4 CR0 ;;
output_row:
{% for b in range(blocks) %}
    SET LR6 LR4 ; SET LR7 LR1 ; SET LR8 CR0 ;;
    {% if b %} INC LR6 {{ b }} ;; {% endif %}
    MULT.EE LR0 CR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ;;
input_channel_{{b}}:
{% for y in range(kh) %}
    LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR0 {% if b + 1 < pitch %}; ADD LR13 LR6 CR1{% endif %} ;;
{% if b + 1 < pitch %}
    LD.MULT.CYCLIC LR13 {{ cr.in0 }} LR9 ;;
{% endif %}
    LD.MULT R0 LR7 {{ cr.weights }} ;;
{% for x in range(kw) %}
    MULT.RC.VE LR{{ 10+x }} LR{{ 10+x }} 0 LR0 {{ full }} {{ q }} ; ACC.ADD {% if x == 0 %}; INC LR7 1 {% endif %}{% if x == kw - 1 %}; LD.MULT R0 LR7 {{ cr.weights }}{% endif %};;
{% endfor %}
{% for x in range(kw) %}
    MULT.RC.VE LR{{ 10+x }} LR{{ 10+x }} 0 LR0 {{ full }} {{ q }} ; ACC.ADD {% if x == 0 %}; INC LR7 1 {% endif %}{% if x == kw - 1 %}; INC LR6 {{ pitch }}{% endif %};;
{% endfor %}
{% endfor %}
    ADD LR6 LR6 {{ cr.plane }} ;;
    DEC LR6 {{ kh * pitch }} ; INC LR8 1 ; BLT.S LR8 {{ cr.channel_end }} input_channel_{{b}} ;;
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail ~ '.L' if b == blocks - 1 else full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    INC LR3 1 ;;
{% endfor %}
    INC LR4 {{ pitch }} ; INC LR2 1 ; BLT.S LR2 {{ cr.height_end }} output_row ;;
    ADD LR1 LR1 {{ cr.weight_step }} ; INC LR5 1 ; BLT.S LR5 {{ cr.output_end }} output_channel ;;
    HALT ;;
