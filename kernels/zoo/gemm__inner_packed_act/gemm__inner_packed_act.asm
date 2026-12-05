{% macro coeff(reg) %}LD.MULT {{ reg }} LR11 {{ cr.w }} ; INC LR11 1 ;;{% endmacro %}
{% macro mac(src, mode) %}MULT.RC.VE LR0 {{ src }} 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; ACC.{{ mode }}{% endmacro %}
{% macro bias_row(mode) %}LD.MULT.CYCLIC LR11 {{ cr.w }} LR0 ; INC LR11 1 ;;
{{ mac('CR1', mode) }} ;;{% endmacro %}
{% macro load_input() %}LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ; ADD LR4 LR4 {{ cr.tiles }}{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR5 CR0 ;;
    INC LR1 128 ; SET LR6 {{ cr.n }} ; SET LR9 CR0 ;;
    DEC LR5 1 ;;
channel:
    SET LR12 CR0 ; SET LR7 {{ cr.tiles }} ;;
tile:
    SET LR11 LR9 ; SET LR4 LR12 ; SET LR14 CR0 ;;
    INC LR14 {{ chunks }} ; DEC LR11 1 ; SUB LR4 LR4 {{ cr.tiles }} ;;
    {{ bias_row('ADD.FIRST') }}
    {{ bias_row('ADD') }}
    {{ bias_row('ADD') }}
chunk:
    SET LR2 CR0 ; SET LR3 LR1 ; SET LR8 LR4 ;;
{% if k % 128 %}
    BNE LR14 CR1 load_coeff ;;
    SET LR3 CR0 ;;
    INC LR3 {{ k % 128 }} ;;
load_coeff:
{% endif %}
    {{ coeff('R0') }}
    {{ coeff('R1') }}
    {{ load_input() }} ; DEC LR3 1 ;;
reduce:
    {{ mac('LR2', 'ADD') }} ;;
    {{ mac('LR2', 'ADD') }} ; ADD LR2 LR2 LR1 ; BLT.S LR2 LR3 next_scalar ;;
    {{ coeff('R0') }}
    SET LR4 LR8 ; SET LR2 CR0 ;;
{% if k <= 32 %}
    DEC LR2 1 ; {{ load_input() }} ;;
{% for i in range(k) %}
    {{ mac('LR2', 'ADD') }} ; INC LR2 1 {% if not loop.last %}; {{ load_input() }}{% endif %} ;;
{% endfor %}
{% else %}
    {{ load_input() }} ;;
reduce_low:
    {{ mac('LR2', 'ADD') }} ; BLT.S LR2 LR3 low_next ;;
{% endif %}
    DEC LR14 1 ; BNE LR14 CR1 chunk ;;
    BNE LR7 CR1 full_tile ;;
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; INC LR12 1 ;;
    ADD LR9 LR11 CR1 ; DEC LR6 1 ; BNE LR6 CR1 channel ;;
    HALT ;;
full_tile:
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.full_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; INC LR12 1 ; DEC LR7 1 ; B tile ;;
next_scalar:
    {{ load_input() }} ; DEC LR2 127 ; B reduce ;;
{% if k > 32 %}
low_next:
    {{ load_input() }} ; INC LR2 1 ; B reduce_low ;;
{% endif %}
