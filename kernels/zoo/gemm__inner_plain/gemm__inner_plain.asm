{% set nchunks = (s0_k + 127) // 128 %}
{% macro mac(prefetch, lane='LR3') %}
    MULT.RC.VE LR0 {{ lane }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{% if prefetch %} ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0{% endif %}
{%- endmacro %}
{% macro write(ds) %}
    SET LR3 LR15 ; SET LR15 CR0 ;;
gather_{{ ds | replace('.', '_') }}:
    LD.MULT R0 LR2 {{ cr.in1 }} ;;
    MULT.EE LR3 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; AGG.SUM LR15 {{ cr.one }}.L ; INC LR2 {{ s0_m // 128 }} ;;
    INC LR3 {{ s0_m % 128 }} ;;
    BLT.S LR3 {{ cr.width }} gather_nowrap_{{ ds | replace('.', '_') }} ;;
    DEC LR3 128 ; INC LR2 1 ;;
gather_nowrap_{{ ds | replace('.', '_') }}:
    INC LR15 1 ; BLT.S LR15 LR13 gather_{{ ds | replace('.', '_') }} ;;
    SET LR15 LR3 ; INC LR7 1 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ;;
{%- endmacro %}
    SET LR0 CR0 ; SET LR12 CR0 ; SET LR7 CR0 ;;
    SET LR8 {{ cr.rows }} ; SET LR9 CR0 ; SET LR10 CR0 ;;
    SET LR13 CR0 ; SET LR14 CR0 ; SET LR1 CR0 ;;
    INC LR9 125 ; INC LR10 {{ (s0_k - 1) % 128 + 1 }} ; DEC LR12 1 ;;
    DEC LR10 3 ; SET LR7 LR12 ; SET LR5 LR12 ;;
    INC LR13 127 ;;
row:
    SET LR4 CR0 ; SET LR11 {{ cr.tiles }} ; SET LR2 LR1 ;;
    SET LR15 LR14 ;;
tile:
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; SET LR6 LR5 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ;;
{% for j in range(nchunks) %}
{% set count = [128, s0_k - 128 * j] | min %}
    INC LR6 1 ; LD.MULT R0 LR6 {{ cr.in0 }} ; SET LR3 {{ 'LR12' if count > 1 else 'CR0' }} ;;
{% if count > 1 %}
k_chunk_{{ j }}:
    {{ mac(true) }} ; INC LR3 1 ; BLT.S LR3 {{ 'LR9' if count == 128 else 'LR10' }} k_chunk_{{ j }} ;;
{% endif %}
    {{ mac(not loop.last, 'LR13' if count == 128 else 'LR10') }} ;;
{% endfor %}
    BEQ LR11 CR1 tail ;;
    {{ write(cr.full) }}
    INC LR4 1 ; DEC LR11 1 ; BNE LR11 CR1 tile ;;
    B next_row ;;
tail:
    {{ write(cr.tail) }}
next_row:
    INC LR14 1 ;;
    BLT.S LR14 {{ cr.width }} row_nowrap ;;
    SET LR14 CR0 ; INC LR1 1 ;;
row_nowrap:
    SET LR5 LR6 ; DEC LR8 1 ; BNE LR8 CR1 row ;;
    HALT ;;
