{# Split signs before clamping to preserve values in mixed-magnitude rows. #}
{% macro chunk(ds) %}
    MULT.RC.VE LR0 {{ cr.scale_up }} 0 LR0 {{ cr.one_full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE relu {{ cr.one_full }}.L {{ cr.qf_in0 }}.L {{ cr.work }} LR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.work }} LR10 ;;
    MULT.RC.VE LR10 CR1 0 LR0 {{ cr.one_full }}.L {{ cr.qf_in0 }}.L ; ACC.SUB.FIRST ;;
    MULT.EE LR10 {{ cr.neg_hi }} 0 LR0 {{ cr.one_full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ; ACTIVATE.QUANTIZE identity {{ cr.one_full }}.L {{ cr.qf_in0 }}.L {{ cr.work2 }} LR0 ;;
    MULT.RC.VE LR0 {{ cr.scale_up }} 0 LR0 {{ cr.one_full }}.L {{ cr.qf_in0 }}.L ; ACC.SUB.FIRST ; ACTIVATE.QUANTIZE relu {{ cr.one_full }}.L {{ cr.qf_in0 }}.L {{ cr.work }} LR0 ; LD.MULT R0 LR0 {{ cr.work2 }} ;;
    LD.MULT.CYCLIC LR0 {{ cr.work }} LR10 ;;
    MULT.RC.VE LR10 CR1 0 LR0 {{ cr.one_full }}.L {{ cr.qf_in0 }}.L ; ACC.SUB.FIRST ;;
    MULT.EE LR10 {{ cr.lower }} 0 LR0 {{ cr.one_full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.one_full }}.L {{ cr.qf_in0 }}.L ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{ cr.one_full }}.L {{ cr.qf_in0 }}.L {{ cr.work }} LR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.work }} LR10 ; INC LR1 1 ;;
    MULT.RC.VE LR10 {{ cr.scale_down }} 0 LR0 {{ cr.one_full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
{% endmacro %}
{% macro rows(n, label) %}
{% if n > 32 %}
    SET LR5 CR0 ; SET LR14 CR0 ;;
    INC LR14 {{ n - 1 }} ;;
{{ label }}:
    {{ chunk(cr.one_full) }}
    INC LR5 1 ; BLT.S LR5 LR14 {{ label }} ;;
{% else %}
{% for i in range(n) %}
    {{ chunk(cr.one_full) }}
{% endfor %}
{% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    LD.LUT 0 {{ cr.lut_exp2 }} LR0 ;;
{% for i in range(1, 5) %}
    INC LR0 1 ; LD.LUT {{ i }} {{ cr.lut_exp2 }} LR0 ;;
{% endfor %}
    SET LR0 CR0 ; INC LR10 128 ;;
    MULT.EE LR0 CR0 0 LR0 {{ cr.one_full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE exp2 {{ cr.one_full }}.L {{ cr.qf_in0 }}.L {{ cr.work }} LR0 ;;
    LD.MULT R1 LR0 {{ cr.work }} ;;
    DEC LR2 1 ; SET LR3 CR0 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
plane:
{% if in0_d2 > 9 %}
    SET LR4 CR0 ;;
group:
    {{ rows((9 * in0_d3 - 1) // 128, 'full_rows') }}
    {{ chunk(cr.group_tail) }}
    INC LR4 1 ; BLT.S LR4 LR15 group ;;
{% endif %}
{% set valid = ((in0_d2 - 1) % 9 + 1) * in0_d3 %}
    {{ rows((valid - 1) // 128, 'last_rows') }}
    {{ chunk(cr.last_tail) }}
{% set zeros = ((9 * in0_d3 + 127) // 128) - ((valid + 127) // 128) %}
{% if zeros > 0 %}
    SET LR5 CR0 ; SET LR14 CR0 ;;
    INC LR14 {{ zeros - 1 }} ;;
zero_rows:
    MULT.EE LR10 CR0 0 LR0 {{ cr.one_full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity CR0.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR1 1 ; INC LR2 1 ; INC LR5 1 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; BLT.S LR5 LR14 zero_rows ;;
{% endif %}
    INC LR3 1 ; BLT.S LR3 LR13 plane ;;
    HALT ;;
