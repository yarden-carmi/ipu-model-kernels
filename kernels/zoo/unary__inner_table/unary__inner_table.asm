{% macro lut_row(base, i) %}
    LD.LUT {{ i }} {{ base }} LR13 ; INC LR13 1
{% endmacro %}
{% macro gelu_sample(ds, offset, dest) %}
    MULT.RC.VE LR7 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.SUB.FIRST ; LD.MULT.CYCLIC {{ offset }} {{ cr.neg }} LR13 ;;
    MULT.RC.VV LR7 R1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
    MULT.RC.VV LR7 R1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
    MULT.RC.VE LR13 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
    MULT.RC.VV LR13 R1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.SUB ; LD.MULT R0 LR0 {{ cr.neg }} ;;
    MULT.RC.VV LR13 R1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.SUB ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ; ACTIVATE.QUANTIZE generic {{ ds }}.L {{ cr.qf_in0 }}.L {{ cr.correction }} {{ dest }} ;;
{% endmacro %}
{% macro load_lut(base, start=0) %}
{% for i in range(start, 5) %}
    {{ lut_row(base, i) }} ;;
{% endfor %}
{% endmacro %}

{% macro transform(ds, prepared=false, piped=false) %}
{% if act_out0 == 'sqrt' %}
{% if not prepared %}
    SET LR13 CR0 ;;
    {{ load_lut(cr.lut_rsqrt) }}
{% endif %}
    MULT.RC.VE LR0 {{ cr.scale_up }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE rsqrt {{ ds }}.L {{ cr.qf_in0 }}.L {{ cr.correction }} LR0 ; SET LR13 CR0 ;;
    LD.MULT R0 LR0 {{ cr.correction }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; {{ lut_row(cr.lut, 0) }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; {{ lut_row(cr.lut, 1) }} ;;
    {{ load_lut(cr.lut, 2) }}
    ACTIVATE.QUANTIZE generic {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2
{%- elif act_out0 == 'log' %}
    # Route values near zero through the positive LUT's negative identity path.
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_log_floor }}.L ; ACC.ADD.FIRST ;;
    MULT.RC.VE LR0 {{ cr.gate_scale }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.SUB ; ACTIVATE.QUANTIZE relu {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.correction }} LR0 ;;
    LD.MULT R1 LR0 {{ cr.correction }} ; MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR3 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; ACC.SUB ; ACTIVATE.QUANTIZE generic {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2
{%- elif act_out0 == 'gelu' %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.SUB.FIRST ; LD.MULT R0 LR0 {{ cr.neg }} ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ; ACTIVATE.QUANTIZE identity {{ ds }}.L {{ cr.qf_in0 }}.L {{ cr.correction }} LR3 ; LD.MULT R1 LR3 {{ cr.neg }} ;;
    LD.MULT R0 LR3 {{ cr.correction }} ;;
    # Use the linear term near zero, where the LUT has too little resolution.
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR7 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE relu {{ ds }}.L {{ cr.qf_in0 }}.L {{ cr.correction }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.correction }} ;;
    MULT.VE LR0 {{ cr.gate_scale }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.SUB.FIRST ; LD.MULT R0 LR4 {{ cr.neg }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE relu {{ ds }}.L {{ cr.qf_in0 }}.L {{ cr.correction }} LR4 ; LD.MULT.CYCLIC LR3 {{ cr.correction }} LR7 ;;
    LD.MULT R1 LR4 {{ cr.correction }} ;;
{% set sample_regs = ['LR8', 'LR9'] %}
{% for reg in ['LR11', 'LR8'] %}
    {{ gelu_sample(ds, reg, sample_regs[loop.index0]) }}
{% endfor %}
    MULT.RC.VE LR0 CR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ;;
    MULT.RC.VV LR7 R1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.SUB ; LD.MULT R0 LR8 {{ cr.correction }} ;;
{% for reg in sample_regs %}
    MULT.VE LR0 {{ cr.scale_up }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD {% if not loop.last %}; LD.MULT R0 {{ sample_regs[loop.index] }} {{ cr.correction }}{% else %}; LD.MULT R0 LR12 {{ cr.neg }}{% endif %} ;;
{% endfor %}
    MULT.VE LR0 {{ cr.scale_up }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE identity {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 {% if piped %}; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR1 1 ; INC LR2 1 ; INC LR5 1 ; BLT.S LR5 LR10 flat{% endif %}
{%- elif false %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ; ACTIVATE.QUANTIZE generic {{ ds }}.L {{ cr.qf_in0 }}.L {{ cr.correction }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.SUB.FIRST ; SET LR4 CR1 ; LD.MULT R0 LR8 {{ cr.neg }} ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ; ACTIVATE.QUANTIZE identity {{ ds }}.L {{ cr.qf_in0 }}.L {{ cr.correction }} LR4 ;;
    LD.MULT R0 LR4 {{ cr.correction }} ;;
    MULT.VE LR0 {{ cr.gate_scale }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.SUB.FIRST ; LD.MULT R0 LR4 {{ cr.neg }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE relu {{ ds }}.L {{ cr.qf_in0 }}.L {{ cr.correction }} LR4 ;;
    LD.MULT R1 LR4 {{ cr.correction }} ;;
    MULT.RC.VV LR0 R1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR0 {{ cr.correction }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR0 {{ cr.correction }} LR7 ;;
    MULT.RC.VV LR7 R1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.SUB {% if piped %}; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR1 1{% endif %} ;;
    MULT.RC.VV LR7 R1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; LD.MULT R0 LR0 {{ cr.neg }} {% if piped %}; INC LR2 1 ; INC LR5 1 ; BLT.S LR5 LR10 flat{% endif %}
{%- else %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE generic {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 {% if piped %}; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR1 1 ; INC LR2 1 ; INC LR5 1 ; BLT.S LR5 LR10 flat{% endif %}
{%- endif %}
{%- endmacro %}

{% set single_row = out0_d0 == 1 and out0_d1 <= 128 %}
    SET LR13 CR0 ; LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR0 ;;
{% if act_out0 == 'sqrt' %}
{% if single_row %}
    {{ load_lut(cr.lut_rsqrt) }}
{% endif %}
{% else %}
    {{ load_lut(cr.lut) }}
{% endif %}
{% if act_out0 == 'log' %}
    LD.MULT R0 LR0 {{ cr.log_floor }} ; INC LR3 128 ;;
{% elif act_out0 == 'gelu' %}
    SET LR7 CR0 ;;
    INC LR7 128 ;;
    SET LR8 CR0 ; SET LR4 CR1 ; SET LR3 CR1 ;;
    INC LR3 1 ;;
    INC LR8 3 ; SET LR9 CR0 ;;
    INC LR9 4 ;;
    SET LR11 CR0 ; SET LR12 CR0 ; SET LR13 CR0 ;;
    INC LR11 5 ; INC LR12 7 ; INC LR13 192 ;;
    INC LR13 64 ;;
{% endif %}
{% if single_row %}
    {{ transform(cr.tail, true) }} ; HALT ;;
{% elif act_out0 == 'gelu' and out0_d1 % 128 == 0 %}
    # The next input row is loaded while the current result is reconstructed.
    SET LR1 CR0 ; DEC LR2 1 ;;
flat:
    {{ transform(cr.full, piped=true) }} ;;
    HALT ;;
{% else %}
row:
    SET LR6 CR1 ;;
    BEQ LR6 LR14 tail ;;
full_row:
    {{ transform(cr.full) }} ;;
    INC LR2 1 ; INC LR6 1 ;;
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; BLT.S LR6 LR14 full_row ;;
tail:
    {{ transform(cr.tail) }} ;;
    INC LR2 1 ; INC LR5 1 ;;
    BEQ LR5 LR15 done ;;
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; BEQ CR0 CR0 row ;;
done:
    HALT ;;
{% endif %}
