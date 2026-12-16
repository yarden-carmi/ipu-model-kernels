{% set k = s0_k %}
{% set n = s0_n %}
{% set nchunks = (k + 127) // 128 %}
{% set tiles = (n + 127) // 128 %}
{# Output tile = 128 outputs. The bias slot of each tile holds in1 (the binary add's
   second operand), multiplied by CR1 = 1 and accumulated first; then the K products. #}
{% macro mac(prefetch, lane='LR3') %}
    MULT.RC.VE LR0 {{ lane }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{% if prefetch %} ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0{% endif %}
{%- endmacro %}
{% macro write(ds) %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; INC LR7 1
{%- endmacro %}
    SET LR0 CR0 ; SET LR12 CR0 ; SET LR7 CR0 ;;
    SET LR1 CR0 ; SET LR8 {{ cr.rows }} ; SET LR9 CR0 ;;
    SET LR10 CR0 ; SET LR13 CR0 ; SET LR14 CR0 ;;
    INC LR9 125 ; INC LR10 {{ (k - 1) % 128 + 1 }} ; DEC LR12 1 ;;
    DEC LR10 3 ; SET LR7 LR12 ; SET LR5 LR12 ;;
    INC LR13 127 ; INC LR14 {{ (k - 1) % 128 }} ;;
row:
    SET LR4 CR0 ; SET LR11 {{ cr.nb }} ;;
tile:
    LD.MULT.CYCLIC LR1 {{ cr.in1 }} LR0 ; SET LR6 LR5 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; INC LR1 1 ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ;;
{% for j in range(nchunks) %}
{% set count = [128, k - 128 * j] | min %}
    INC LR6 1 ; LD.MULT R0 LR6 {{ cr.in0 }} ; SET LR3 {{ 'LR12' if count > 1 else 'CR0' }} ;;
{% if count > 1 %}
k_chunk_{{ j }}:
    {{ mac(true) }} ; INC LR3 1 ; BLT.S LR3 {{ 'LR9' if count == 128 else 'LR10' }} k_chunk_{{ j }} ;;
{% endif %}
    {{ mac(not loop.last, 'LR13' if count == 128 else 'LR14') }}{% if loop.last and n % 128 == 0 %} ; {{ write(cr.full) }} ; INC LR4 1 ; DEC LR11 1 ; BNE LR11 CR1 tile{% endif %} ;;
{% endfor %}
{% if n % 128 %}
    BEQ LR11 CR1 tail ;;
    {{ write(cr.full) }} ; INC LR4 1 ; DEC LR11 1 ; BNE LR11 CR1 tile ;;
    B next_row ;;
tail:
    {{ write(cr.tail) }} ;;
next_row:
{% endif %}
    SET LR5 LR6 ; DEC LR8 1 ; BNE LR8 CR1 row ;;
    HALT ;;
