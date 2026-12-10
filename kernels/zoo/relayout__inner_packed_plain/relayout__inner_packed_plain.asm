    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR2 1 ; SET LR3 CR0 ;;
    {% macro copy(mask) %}
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE identity {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR1 1 ; INC LR2 1 ;;
    {% endmacro %}
    {% macro regular_group() %}
    {% for i in range((in0_d3 * 9 + 127) // 128) %}
    {{ copy(cr.normal_tail if loop.last else cr.active) }}
    {% endfor %}
    {% if ((in0_d3 * 9 + 511) // 512 * 4 - (in0_d3 * 9 + 127) // 128) %}
    INC LR1 {{ (in0_d3 * 9 + 511) // 512 * 4 - (in0_d3 * 9 + 127) // 128 }} ;;
    {% endif %}
    {% endmacro %}
plane:
    {% if 1 < (in0_d2 + 8) // 9 <= 32 and ((in0_d2 + 8) // 9) * (3 * ((in0_d3 * 9 + 127) // 128) + 1) < 400 %}
    {% for g in range((in0_d2 + 8) // 9 - 1) %}
    {{ regular_group() }}
    {% endfor %}
    {% elif in0_d2 > 9 %}
    SET LR4 CR0 ;;
group:
    {{ regular_group() }}
    INC LR4 1 ; BLT.S LR4 {{ cr.group_limit }} group ;;
    {% endif %}
    {% set valid = in0_d3 * ((in0_d2 - 1) % 9 + 1) %}
    {% for i in range((in0_d3 * 9 + 127) // 128) %}
    {% if i < (valid + 127) // 128 %}
    {{ copy(cr.final_tail if i == (valid - 1) // 128 else cr.active) }}
    {% else %}
    {{ copy(cr.zero) }}
    {% endif %}
    {% endfor %}
    {% if ((in0_d3 * 9 + 511) // 512 * 4 - (in0_d3 * 9 + 127) // 128) %}
    INC LR1 {{ (in0_d3 * 9 + 511) // 512 * 4 - (in0_d3 * 9 + 127) // 128 }} ;;
    {% endif %}
    INC LR3 1 ; BLT.S LR3 {{ cr.planes_limit }} plane ;;
    HALT ;;
