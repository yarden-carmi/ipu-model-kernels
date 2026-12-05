{% macro coeff(reg) %}
    LD.MULT {{ reg }} LR11 {{ cr.w }} ; INC LR11 1
{%- endmacro %}
{% macro mac(src, mode) %}
    MULT.RC.VE LR0 {{ src }} 0 LR0 {{ cr.tail_ds if tiles == 1 else cr.full_ds }}.L {{ cr.qf_in0 }}.L ; ACC.{{ mode }}
{%- endmacro %}
{% macro bias_row(mode) %}
    LD.MULT.CYCLIC LR11 {{ cr.w }} LR0 ; INC LR11 1 ;;
    {{ mac('CR1', mode) }} ;;
{%- endmacro %}
{% macro load_input() %}
    LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ; ADD LR4 LR4 LR10
{%- endmacro %}
{% macro store(ds) %}
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1
{%- endmacro %}
{% if in0_d0 == 1 and in0_d2 == 1 and in0_d3 == 1 and k < 128 %}
{# Read lane zero of each channel row once and gather the dot operand. #}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    SET LR4 CR0 ; SET LR5 CR0 ; SET LR6 CR0 ;;
    SET LR7 CR0 ; SET LR8 CR0 ; SET LR9 {{ cr.n }} ;;
    INC LR8 {{ [0, k - 2] | max }} ; LD.MULT R0 LR0 {{ cr.w }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD2 LRD4 7 ; INC LR6 1 ; LD.MULT R0 LR0 {{ cr.in0 }} ;;
gather:
{% if k > 1 %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD2 LRD4 7 ; ADDBI LRD4 1 ; INC LR7 1 ; LD.MULT R0 LR7 {{ cr.in0 }} ; BLT.S LR7 LR8 gather ;;
{% endif %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD2 LRD4 7 ; ADDBI LRD4 1 ; ACTIVATE.QUANTIZE identity {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L {{ cr.packed }} LR0 ; LD.MULT.CYCLIC LR6 {{ cr.w }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.packed }} ; SET LR7 CR0 ;;
    DEC LR7 1 ;;
dot:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR0 {{ cr.full_ds }}.L ; LD.MULT.CYCLIC LR6 {{ cr.w }} LR0 ; INC LR6 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR0 {{ cr.full_ds }}.L ; LD.MULT.CYCLIC LR6 {{ cr.w }} LR0 ; INC LR6 1 ; INC LR7 1 ; DEC LR9 1 ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; BNE LR9 CR1 dot ;;
    HALT ;;
{% elif tiles > 1 %}
{# Broadcast coefficient rows give each scalar its own quantization scale. #}
{% macro wide_step(last) %}
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; {{ coeff('R0') }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD {% if not last %} ; {{ load_input() }} {% endif %} ;;
{% if not last %}    {{ coeff('R0') }} ;;
{% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR8 CR0 ;;
    SET LR15 {{ cr.out0_d0 }} ; DEC LR5 1 ;;
wide_batch:
    SET LR9 CR0 ; SET LR6 {{ cr.n }} ;;
wide_channel:
    SET LR12 LR8 ; SET LR13 {{ cr.in0_d2 }} ;;
wide_row:
    SET LR7 {{ cr.tile_or_pair_span }} ;;
wide_tile:
    SET LR11 LR9 ; SUB LR4 LR12 LR10 ;;
    DEC LR11 1 {% if k > 32 %} ; SET LR14 CR0 {% endif %} ;;
    {{ coeff('R0') }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; {{ coeff('R0') }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; {{ load_input() }} ;;
{% if k <= 32 %}
    {{ coeff('R0') }} ;;
{% for i in range(k) %}{{ wide_step(loop.last) }}{% endfor %}
{% else %}
    {{ coeff('R0') }} ; INC LR14 {{ k }} ;;
wide_reduce:
    {{ wide_step(true) }}
    DEC LR14 1 ; BEQ LR14 CR0 wide_finish ;;
    {{ load_input() }} ;;
    {{ coeff('R0') }} ; B wide_reduce ;;
wide_finish:
{% endif %}
    BNE LR7 CR1 wide_full ;;
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ;;
    INC LR12 1 ; DEC LR13 1 ; BNE LR13 CR1 wide_row ;;
    ADD LR9 LR11 CR1 ; DEC LR6 1 ; BNE LR6 CR1 wide_channel ;;
    ADD LR8 LR8 {{ cr.batch_stride }} ; DEC LR15 1 ; BNE LR15 CR1 wide_batch ;;
    HALT ;;
wide_full:
    {{ store(cr.full_ds) }} ; INC LR12 1 ; DEC LR7 1 ; B wide_tile ;;
{% else %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR5 CR0 ;;
    INC LR1 128 ; SET LR8 CR0 ; SET LR15 {{ cr.out0_d0 }} ;;
    DEC LR5 1 ;;
batch:
    SET LR9 CR0 ; SET LR6 {{ cr.n }} ;;
channel:
    SET LR12 LR8 ; SET LR13 {{ cr.in0_d2 }} ;;
row:
    SET LR11 LR9 ; SET LR4 LR12 ; SET LR14 CR0 ;;
    INC LR14 {{ chunks }} ; DEC LR11 1 ; SUB LR4 LR4 LR10 ;;
{% if k <= 32 %}
    LD.MULT.CYCLIC LR11 {{ cr.w }} LR0 ; INC LR11 1 ; SET LR2 CR0 ; SET LR3 LR1 ;;
    {{ mac('CR1', 'ADD.FIRST') }} ; LD.MULT.CYCLIC LR11 {{ cr.w }} LR0 ; INC LR11 1 ;;
    {{ mac('CR1', 'ADD') }} ; {{ coeff('R0') }} ;;
    {{ coeff('R1') }} ; INC LR12 1 ;;
    {{ load_input() }} ;;
{% for i in range(k) %}
    {{ mac('LR2', 'ADD') }} {% if i %} ; INC LR2 1 {% endif %} ;;
    {{ mac('LR3', 'ADD') }} {% if i %} ; INC LR3 1 {% endif %} {% if not loop.last %} ; {{ load_input() }} {% else %} ; {{ store(cr.tail_ds) }} ; DEC LR13 1 ; BNE LR13 CR1 row {% endif %} ;;
{% endfor %}
{% else %}
    {{ bias_row('ADD.FIRST') }}
    {{ bias_row('ADD') }}
chunk:
    SET LR2 CR0 ; SET LR3 LR1 ; SET LR7 LR1 ;;
{% if k % 128 %}
    BNE LR14 CR1 load_coeff ;;
    SET LR3 CR0 ;;
    INC LR3 {{ k % 128 }} ;;
load_coeff:
{% endif %}
    {{ coeff('R0') }} ;;
    {{ coeff('R1') }} ;;
    {{ load_input() }} ; DEC LR3 1 ;;
reduce:
    {{ mac('LR2', 'ADD') }} ;;
    {{ mac('LR7', 'ADD') }} ; BLT.S LR2 LR3 next_scalar ;;
    DEC LR14 1 ; BNE LR14 CR1 chunk ;;
    {{ store(cr.tail_ds) }} ; INC LR12 1 ; DEC LR13 1 ; BNE LR13 CR1 row ;;
{% endif %}
    ADD LR9 LR11 CR1 ; DEC LR6 1 ; BNE LR6 CR1 channel ;;
    ADD LR8 LR8 {{ cr.batch_stride }} ; DEC LR15 1 ; BNE LR15 CR1 batch ;;
    HALT ;;
{% if k > 32 %}
next_scalar:
    {{ load_input() }} ; INC LR2 1 ; INC LR7 1 ; B reduce ;;
{% endif %}
{% endif %}
