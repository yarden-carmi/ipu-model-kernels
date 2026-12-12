    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    LD.MULT R0 LR0 {{ cr.in1 }} ; SET LR3 CR0 ;;
{% set state = namespace(row=-1) %}
{% for h in range(out0_d1) %}
{% for t in range(out0_d2) %}
{% for c in range((out0_d3 + 127) // 128) %}
    {% set offset = [0, in0_d2 - 2 * numel] | max + h * out0_d3 + c * 128 %}
    {% set row = t * ((in0_d2 + 127) // 128) + offset // 128 %}
    {% if row != state.row %}
    SET LR2 CR0 ;;
    {% for i in range((row + 126) // 127) %}INC LR2 {{ [127, row - i * 127] | min }} ;;{% endfor %}
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
    {% set state.row = row %}
    {% endif %}
    SET LR1 CR0 ;;
    {% if offset % 128 %}INC LR1 {{ offset % 128 }} ;;{% endif %}
    MULT.RC.VV LR1 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    INC LR3 1 ;;
{% endfor %}
{% endfor %}
{% endfor %}
    HALT ;;
