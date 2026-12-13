{% set k = (s2_channels + 127) // 128 %}
{% set full = cr.norm_tail ~ '.H' %}
{% set tail = cr.norm_tail ~ '.L' %}
{% set s = cr.scratch_qf ~ '.L' %}
{% set q = cr.scratch_qf ~ '.H' %}
{% macro load_weight() %}LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1{% endmacro %}
{% macro add_store(ds) %}
    SET LR12 LR5 ;;
    INC LR12 8 ;;
    ACTIVATE.QUANTIZE identity {{ ds }} {{ cr.qf_in0 }}.L {{ cr.tmp }} LR12 ;;
    LD.MULT R0 LR12 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR5 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ cr.qf_in1 }}.L ; ACC.ADD ;;
    ACTIVATE.QUANTIZE identity {{ ds }} {{ cr.qf_in0 }}.L {{ cr.tmp }} LR12 ; INC LR5 1 ;;
{% endmacro %}
    SET LR0 CR0 ;;
{% for i in range(5) %}
    {% if not loop.first %}INC LR0 1 ;{% endif %} LD.LUT {{ i }} {{ cr.lut_rsqrt }} LR0 ;;
{% endfor %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR8 CR0 ;;
    SET LR10 CR0 ;;
{% for i in range((out0_d0 * out0_d1) // 255) %}    INC LR10 255 ;;{% endfor %}
{% if (out0_d0 * out0_d1) % 255 %}    INC LR10 {{ (out0_d0 * out0_d1) % 255 }} ;;{% endif %}
row:
    SET LR4 CR0 ; SET LR6 CR0 ;;
    DEC LR4 1 ;;
    INC LR6 {{ (s0_n + 127) // 128 }} ; {{ load_weight() }} ;;
tile:
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; {{ load_weight() }} ; SET LR2 LR8 ; SET LR15 CR0 ;;
    SET LR3 LR15 ;;
    SET LR14 CR0 ;;
{% for i in range(s0_k // 255) %}    INC LR14 255 ;;{% endfor %}
{% if s0_k % 255 %}    INC LR14 {{ s0_k % 255 }} ;;{% endif %}
chunk:
    LD.MULT R0 LR2 {{ cr.in0 }} ; DEC LR3 1 ; SET LR12 LR15 ;;
    INC LR12 {{ in0_d3 - 2 }} ;;
lane:
    MULT.RC.VE LR0 LR3 0 LR0 {{ full }} {{ cr.qf_in0 }}.L ; ACC.ADD ; {{ load_weight() }} ; INC LR3 1 ; BLT.S LR3 LR12 lane ;;
    DEC LR14 {{ in0_d3 }} ;;
advance:
    BEQ LR15 CR0 to_upper ;;
    SET LR15 CR0 ; INC LR2 1 ; B next_chunk ;;
to_upper:
    INC LR15 {{ in0_d3 }} ;;
next_chunk:
    SET LR3 LR15 ;;
    BNE LR14 CR0 chunk ;;
finish:
    DEC LR6 1 ; BEQ LR6 CR1 last_tile ;;
    {{ add_store(full) }}
    B tile ;;
last_tile:
    {{ add_store(tail) }}
    INC LR8 {{ (s0_k + 127) // 128 }} ;;
next_row:
    DEC LR10 1 ; BNE LR10 CR1 row ;;
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    INC LR2 8 ;;
    INC LR3 128 ; SET LR4 CR0 ;;
    INC LR4 1 ;;
    SET LR10 CR0 ; SET LR14 CR0 ;;
norm_row:
    MULT.VE LR0 CR0 0 LR0 {{ full }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; SET LR5 LR2 ; LD.MULT.CYCLIC LR5 {{ cr.tmp }} LR3 ;;
{% for i in range(k) %}
    MULT.RC.VS LR3 0 LR0 {{ tail if loop.last else full }} {{ cr.qf_in0 }}.L ; AGG.SUM{% if loop.first %}.FIRST{% endif %} LR0 {{ tail if loop.last else full }}{% if not loop.last %} ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.tmp }} LR3{% endif %} ;;
{% endfor %}
    SET LR9 CR0 ; ACTIVATE.QUANTIZE identity {{ full }} {{ s }} {{ cr.tmp }} LR0 ;;
    INC LR9 {{ 2 * k }} ;;
    LD.MULT.CYCLIC LR9 {{ cr.norm }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.tmp }} ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ full }} {{ s }} ; ACC.ADD.FIRST ; SET LR6 CR0 ;;
    INC LR6 6 ; ACTIVATE.QUANTIZE identity {{ full }} {{ s }} {{ cr.tmp }} LR6 ;;
    LD.MULT R0 LR6 {{ cr.tmp }} ;;
    MULT.VE LR0 {{ cr.final_scale }} 0 LR0 {{ full }} {{ s }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE relu6 {{ full }} {{ s }} {{ cr.tmp }} LR6 ;;
    LD.MULT R0 LR0 {{ cr.tmp }} ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ full }} {{ s }} ; ACC.ADD.FIRST ; INC LR9 1 ; LD.MULT R0 LR9 {{ cr.norm }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ s }} ; ACC.ADD ; ACTIVATE.QUANTIZE rsqrt {{ full }} {{ s }} {{ cr.tmp }} LR0 ;;
    LD.MULT.CYCLIC LR6 {{ cr.tmp }} LR3 ;;
    LD.MULT R0 LR0 {{ cr.tmp }} ;;
    MULT.RC.VV LR3 R0 0 LR0 {{ full }} {{ s }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.tmp }} LR0 ; ADD LR12 LR3 LR3 ;;
    SET LR6 CR0 ; SET LR5 LR2 ;;
    MULT.VE LR0 CR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; INC LR6 5 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR6 ; LD.MULT R0 LR2 {{ cr.tmp }} ;;
    LD.MULT.CYCLIC LR6 {{ cr.tmp }} LR12 ; SET LR8 CR0 ;;
{% for i in range(k) %}
    MULT.VE LR0 {{ cr.input_scale }} 0 LR0 {{ full }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR4 ;;
    LD.MULT R0 LR4 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.SUB ; INC LR4 1 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR4 ;;
    LD.MULT R0 LR4 {{ cr.tmp }} ;;
{% for j in range(2) %}
    MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ q }} ; ACC.{% if loop.first %}ADD.FIRST{% else %}ADD{% endif %} ;;
    MULT.RC.VV LR12 R0 0 LR0 {{ full }} {{ q }} ; ACC.ADD{% if loop.last %} ; DEC LR4 1 ; LD.MULT R0 LR4 {{ cr.tmp }}{% endif %} ;;
{% endfor %}
{% for j in range(2) %}
    MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ q }} ; ACC.ADD ;;
    MULT.RC.VV LR12 R0 0 LR0 {{ full }} {{ q }} ; ACC.ADD{% if loop.last %} ; ACTIVATE.QUANTIZE identity {{ full }} {{ s }} {{ cr.tmp }} LR4{% endif %} ;;
{% endfor %}
    LD.MULT.CYCLIC LR4 {{ cr.tmp }} LR3 ;;
    LD.MULT R0 LR8 {{ cr.norm }} ;;
    MULT.RC.VV LR3 R0 0 LR0 {{ full }} {{ s }} ; ACC.ADD.FIRST ; INC LR8 {{ k }} ; LD.MULT R0 LR8 {{ cr.norm }} ;;
    MULT.RC.VV LR3 R0 0 LR0 {{ full }} {{ s }} ; ACC.ADD ; DEC LR8 {{ k - 1 }} ;;
    SET LR6 LR5 ;;
    DEC LR6 8 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ tail if loop.last else full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; INC LR5 1{% if not loop.last %} ; LD.MULT R0 LR5 {{ cr.tmp }}{% endif %} ;;
{% endfor %}
    SET LR2 LR5 ; INC LR10 1 ; SET LR14 CR0 ;;
{% for i in range((out0_d0 * out0_d1) // 255) %}    INC LR14 255 ;;{% endfor %}
{% if (out0_d0 * out0_d1) % 255 %}    INC LR14 {{ (out0_d0 * out0_d1) % 255 }} ;;{% endif %}
    BLT.S LR10 LR14 norm_row ;;
    HALT ;;
