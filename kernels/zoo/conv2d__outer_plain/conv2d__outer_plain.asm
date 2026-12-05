{% set chunks = (in0_d1 + 127) // 128 %}
{% macro step(reg, n) %}
{% for k in range(0, n|abs, 255) %}
    {{ 'INC' if n > 0 else 'DEC' }} {{ reg }} {{ [255, (n|abs)-k]|min }} ;;
{% endfor %}
{% endmacro %}
    SET LR11 CR0 ; SET LR12 CR0 ; SET LR13 CR0 ;;
    SET LR15 CR0 ;;
channel:
    SET LR1 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    {{ step('LR3', -padding * (in0_d3 + 1) * chunks) }}
row:
    LD.MULT.CYCLIC LR13 {{ cr.weights }} LR15 ; SET LR4 CR0 ;;
    MULT.RC.VE LR15 CR1 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
pixel:
    SET LR6 LR13 ;;
    INC LR6 1 ;;
{% for y in range(kh) %}
{% for x in range(kw) %}
    SET LR9 LR1 ; SET LR10 LR2 ;;
    {{ step('LR9', y-padding) }}
    {{ step('LR10', x-padding) }}
    BLT.S LR9 CR0 skip_{{y}}_{{x}} ;;
    BGE.S LR9 {{ cr.input_hw }}.L skip_{{y}}_{{x}} ;;
    BLT.S LR10 CR0 skip_{{y}}_{{x}} ;;
    BGE.S LR10 {{ cr.input_hw }}.H skip_{{y}}_{{x}} ;;
    SET LR7 LR3 ;;
    {{ step('LR7', (y * in0_d3 + x) * chunks) }}
    LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR15 ;;
{% for c in range(chunks) %}
    LD.MULT R0 LR6 {{ cr.weights }} {% if c + 1 < chunks %}; INC LR7 1{% endif %} ;;
    MULT.RC.VV LR15 R0 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR4 {{ cr.full }}.L {% if c + 1 < chunks %}; LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR15{% endif %} ; INC LR6 1 ;;
{% endfor %}
    B end_{{y}}_{{x}} ;;
skip_{{y}}_{{x}}:
    {{ step('LR6', chunks) }}
end_{{y}}_{{x}}:
{% endfor %}
{% endfor %}
    INC LR4 1 ; INC LR2 1 ; {{ 'INC LR3 ' ~ (stride * chunks) }} ;;
    BLT.S LR2 {{ cr.ends }}.H next_x ;;
    SET LR2 CR0 ; INC LR1 1 ;;
    {{ step('LR3', (stride * in0_d3 - out0_d3 * stride) * chunks) }}
next_x:
    BGE.S LR1 {{ cr.ends }}.L last_row ;;
    BLT.S LR4 {{ cr.limit }} pixel ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR11 ;;
    INC LR11 1 ; B row ;;
last_row:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR11 ;;
    INC LR11 1 ; INC LR12 1 ;;
    {{ step('LR13', 1 + kh * kw * chunks) }}
    BLT.S LR12 {{ cr.out0_d1 }} channel ;;
    HALT ;;
