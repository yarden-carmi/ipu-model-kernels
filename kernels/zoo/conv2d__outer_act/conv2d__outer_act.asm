{% set chunks = (in0_d1 + 127) // 128 %}
{% set ob = (out0_d1 + 127) // 128 %}
{% set b = 0 %}
{% macro offset(reg, n) %}
{% for k in range(0, n|abs, 255) %}
    {{ 'INC' if n > 0 else 'DEC' }} {{ reg }} {{ [255, n|abs-k]|min }} ;;
{% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR15 CR0 ;;
oy:
    SET LR3 CR0 ;;
ox:
    SET LR4 CR0 ;;
    SET LR14 CR0 ;;
block:
    LD.MULT.CYCLIC LR4 {{ cr.weights }} LR15 ;;
    MULT.RC.VE LR15 CR1 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR4 {{ cr.weights }} LR15 ; INC LR4 1 ;;
    MULT.RC.VE LR15 CR1 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR4 1 ;;
{% for y in range(s0_kh) %}
{% for x in range(s0_kw) %}
    SET LR5 LR2 ; SET LR6 LR3 ;;
    {{ offset('LR5', y - s0_padding) }}
    {{ offset('LR6', x - s0_padding) }}
{% if s0_padding %}
    BLT.S LR5 CR0 skip_{{b}}_{{y}}_{{x}} ;;
    BLT.S LR6 CR0 skip_{{b}}_{{y}}_{{x}} ;;
    SET LR7 CR0 ;; {{ offset('LR7', in0_d2) }}
    BGE.S LR5 LR7 skip_{{b}}_{{y}}_{{x}} ;;
    SET LR7 CR0 ;; {{ offset('LR7', in0_d3) }}
    BGE.S LR6 LR7 skip_{{b}}_{{y}}_{{x}} ;;
{% endif %}
    SET LR7 CR0 ;;
    {% for i in range(in0_d3) %}ADD LR7 LR7 LR5 ;;{% endfor %}
    ADD LR7 LR7 LR6 ;;
    {% for i in range(2) %}ADD LR7 LR7 LR7 ;;{% endfor %}
    SET LR8 CR0 ;;
{% for c in range(chunks) %}
    LD.MULT R0 LR7 {{ cr.in0 }} ; SET LR9 CR0 ;;
    INC LR7 1 ; LD.MULT.CYCLIC LR4 {{ cr.weights }} LR15 ;;
channel_{{b}}_{{y}}_{{x}}_{{c}}:
    MULT.RC.VE LR15 LR9 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR4 {{ cr.weights }} LR15 ; INC LR4 1 ;;
    MULT.RC.VE LR15 LR9 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR4 1 ; INC LR9 1 ; LD.MULT.CYCLIC LR4 {{ cr.weights }} LR15 ; BLT.S LR9 {{ cr.full }}.H channel_{{b}}_{{y}}_{{x}}_{{c}} ;;
{% endfor %}
{% if s0_padding %}
    B after_{{b}}_{{y}}_{{x}} ;;
skip_{{b}}_{{y}}_{{x}}:
    {{ offset('LR4', 2 * s0_cin) }}
after_{{b}}_{{y}}_{{x}}:
{% endif %}
{% endfor %}
{% endfor %}
    LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR15 CR1 0 LR15 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ;;
    INC LR14 1 ;;
    BLT.S LR14 {{ cr.blocks }} block ;;
    INC LR3 1 ; SET LR10 CR0 ;; {{ offset('LR10', out0_d3) }}
    BLT.S LR3 LR10 ox ;;
    INC LR2 1 ; SET LR10 CR0 ;; {{ offset('LR10', out0_d2) }}
    BLT.S LR2 LR10 oy ;;
    HALT ;;
