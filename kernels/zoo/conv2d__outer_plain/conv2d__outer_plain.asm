{% set chunks = (in0_d1 + 127) // 128 %}
{% macro step(r, n) %}
{% for i in range(0, n|abs, 255) %}
    {{ 'INC' if n > 0 else 'DEC' }} {{ r }} {{ [255, (n|abs)-i]|min }} ;;
{% endfor %}
{% endmacro %}
{% macro tap(y,x) %}
    ADD LR7 LR1 CR0 ; ADD LR8 LR2 CR0 ;;
    {% if y %}INC LR7 {{ y }} ;;{% endif %}
    {% if x %}INC LR8 {{ x }} ;;{% endif %}
    BLT.S LR7 CR0 skip_{{y}}_{{x}} ;;
    BGE.S LR7 {{ cr.hw }}.H skip_{{y}}_{{x}} ;;
    BLT.S LR8 CR0 skip_{{y}}_{{x}} ;;
    BGE.S LR8 {{ cr.hw }}.L skip_{{y}}_{{x}} ;;
    SET LR9 LR13 ;;
    {{ step('LR9', (y * in0_d3 + x) * chunks) }}
    LD.MULT R0 LR9 {{ cr.in0 }} ;;
    {% for c in range(chunks) %}
    LD.MULT.CYCLIC LR10 {{ cr.weights }} LR15 ;;
    MULT.RC.VV LR15 R0 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR6 {{ cr.full }}.L ; INC LR10 1 ; INC LR9 1 {% if c + 1 < chunks %}; LD.MULT R0 LR9 {{ cr.in0 }}{% endif %} ;;
    {% endfor %}
    B end_{{y}}_{{x}} ;;
skip_{{y}}_{{x}}:
    {{ step('LR10', chunks) }}
end_{{y}}_{{x}}:
{% endmacro %}
    SET LR0 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    SET LR15 CR0 ;;
channel:
    SET LR1 CR0 ; SET LR12 CR0 ; SET LR14 CR0 ;;
    SET LR6 CR0 ;;
    {{ step('LR1', -padding) }}
    {{ step('LR12', -padding * in0_d3 * chunks) }}
row:
    SET LR2 CR0 ; SET LR13 LR12 ;;
    {{ step('LR2', -padding) }}
    {{ step('LR13', -padding * chunks) }}
pixel:
    SET LR10 LR4 ; LD.MULT.CYCLIC LR10 {{ cr.weights }} LR15 ;;
    MULT.RC.VE LR15 CR1 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR6 {{ cr.full }}.L ; INC LR10 1 ;;
    {% for y in range(kh) %}{% for x in range(kw) %}{{ tap(y,x) }}{% endfor %}{% endfor %}
    INC LR6 1 ; INC LR2 {{ stride }} ;;
    {{ step('LR13', stride * chunks) }}
    BLT.S LR2 {{ cr.ends }}.L pixel ;;
    INC LR14 1 ; INC LR1 {{ stride }} ;;
    {{ step('LR12', stride * in0_d3 * chunks) }}
    {% if out0_d3 <= 64 %}
    {% if out0_d2 % 2 == 0 %}
    {% else %}
    BEQ LR14 {{ cr.ends }}.H store ;;
    {% endif %}
    BLT.S LR6 {{ cr.packwidth }} row ;;
    {% endif %}
store:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.store }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
    INC LR5 1 ; SET LR6 CR0 ;;
    BLT.S LR14 {{ cr.ends }}.H row ;;
    INC LR0 1 ;;
    {{ step('LR4', 1 + kh * kw * chunks) }}
    BLT.S LR0 {{ cr.cout }} channel ;;
    HALT ;;
