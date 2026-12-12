// Quantized scratch preserves both nonlinear branches and tiny signs at extreme row scales.
// kept isa:scratch-roundtrip: R_ACC cannot be a MULT operand; both branches and the final scale require reloads.
{% macro compute(ds, branch='') %}
    MULT.RC.VE LR10 {{ cr.scale_up }} 0 LR0 {{ cr.active_full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE relu {{ cr.active_full }}.L {{ cr.qf_in0 }}.L {{ cr.work }} LR0 ;;
    MULT.EE LR10 {{ cr.neg_hi }} 0 LR0 {{ cr.active_full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX.FIRST ; LD.MULT.CYCLIC LR0 {{ cr.work }} LR0 ;;
    MULT.RC.VE LR0 {{ cr.floor_scalar }} 0 LR0 {{ cr.active_full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ; ACTIVATE.QUANTIZE identity {{ cr.active_full }}.L {{ cr.qf_in0 }}.L {{ cr.work2 }} LR0 ;;
    MULT.RC.VE LR10 {{ cr.scale_up }} 0 LR0 {{ cr.active_full }}.L {{ cr.qf_in0 }}.L ; ACC.SUB.FIRST ; ACTIVATE.QUANTIZE relu {{ cr.active_full }}.L {{ cr.qf_in0 }}.L {{ cr.work }} LR0 ; LD.MULT R0 LR0 {{ cr.work2 }} ;;
    MULT.EE LR10 {{ cr.lower }} 0 LR0 {{ cr.active_full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX.FIRST ; LD.MULT.CYCLIC LR0 {{ cr.work }} LR0 ;;
    MULT.RC.VE LR0 {{ cr.floor_scalar }} 0 LR0 {{ cr.active_full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.active_full }}.L {{ cr.qf_in0 }}.L ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{ cr.active_full }}.L {{ cr.qf_in0 }}.L {{ cr.work }} LR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.work }} LR0 ;;
    MULT.RC.VE LR0 {{ cr.scale_down }} 0 LR0 {{ cr.active_full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR2 1 ; INC LR3 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR10 {{ branch }} ;;
{% endmacro %}
{% macro group(n, tag, ds) %}
{% set full = n // 128 %}
{% set rem = n % 128 %}
{% set padded = (9 * in0_d3 + 127) // 128 + 3 %}
{% if full > 0 %}
    SET LR8 CR0 ; SET LR9 CR0 ;;
    INC LR9 {{ full - 1 }} ;;
full_{{ tag }}:
    {{ compute(cr.active_full ~ '.L', '; INC LR8 1 ; BLT.S LR8 LR9 full_' ~ tag) }}
{% endif %}
{% if rem %}
    {{ compute(ds) }}
{% endif %}
{% set zeros = padded - (n + 127) // 128 %}
{% if zeros > 0 %}
    SET LR8 CR0 ; SET LR9 CR0 ;;
    INC LR9 {{ zeros - 1 }} ;;
zero_{{ tag }}:
    {{ compute(cr.active_full ~ '.H', '; INC LR8 1 ; BLT.S LR8 LR9 zero_' ~ tag) }}
{% endif %}
{% endmacro %}
    LD.LUT 0 {{ cr.lut_exp2 }} LR7 ;;
{% for i in range(1, 5) %}
    INC LR7 1 ; LD.LUT {{ i }} {{ cr.lut_exp2 }} LR7 ;;
{% endfor %}
    MULT.EE LR0 CR0 0 LR0 {{ cr.active_full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE exp2 {{ cr.active_full }}.L {{ cr.qf_in0 }}.L {{ cr.work }} LR0 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR10 ;;
    LD.MULT R1 LR0 {{ cr.work }} ; DEC LR3 1 ; SET LR12 CR0 ;;
plane:
{% if in0_d2 // 9 > 0 %}
    SET LR11 CR0 ; SET LR13 CR0 ;;
    INC LR13 {{ in0_d2 // 9 - 1 }} ;;
full_group:
    {{ group(9 * in0_d3, 'full', cr.tail ~ '.L') }}
    INC LR11 1 ; BLT.S LR11 LR13 full_group ;;
{% endif %}
{% if in0_d2 % 9 %}
    {{ group((in0_d2 % 9) * in0_d3, 'last', cr.tail ~ '.H') }}
{% endif %}
    INC LR12 1 ; BLT.S LR12 LR6 plane ;;
    HALT ;;
