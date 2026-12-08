# Gather a row of the transposed plane. Only the selected source lane
# contributes; the accumulator lane is the output column within the tile.
{% macro tile(tag, ds, last) %}
    SET LR8 LR12 ; SET LR9 CR0 ; ADD LR2 LR3 LR10 ;;
    SUB LR2 LR2 {{ cr.out_chunks }} ;;
{{ tag }}_chunk:
    SET LR4 CR0 ; ADD LR11 LR9 {{ cr.full }} ;;
    BLT.S LR11 {{ cr.in0_d2 }} {{ tag }}_row ;;
    SET LR11 {{ cr.in0_d2 }} ;;
{{ tag }}_row:
    SUB LR6 LR0 CR1 ; SET LR5 LR8 ; LD.MULT R0 LR5 {{ cr.in0 }}
    {% if tag == 'tail' %}; BEQ {{ last }} CR0 {{ tag }}_store{% endif %} ;;
{{ tag }}_gather:
    MULT.EE LR4 {{ cr.scale }} 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L
    ; AGG.MAX.FIRST LR6 {{ cr.one }}.L ; ADD LR5 LR5 {{ cr.chunks }} ; LD.MULT R0 LR5 {{ cr.in0 }}
    ; INC LR6 1 ; BLT.S LR6 {{ 'LR7' if tag == 'full' else 'LR1' }} {{ tag }}_gather ;;
{{ tag }}_store:
    MULT.EE LR4 {{ cr.scale }} 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L
    ; AGG.MAX.FIRST LR6 {{ cr.one }}.L
    ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2
    ; INC LR6 1 ; INC LR9 1 ; ADD LR2 LR2 {{ cr.out_chunks }} ;;
    INC LR4 1 ; BLT.S LR9 LR11 {{ tag }}_row ;;
    BGE.S LR9 {{ cr.in0_d2 }} {{ tag }}_end ;;
    INC LR8 1 ; BEQ LR0 LR0 {{ tag }}_chunk ;;
{{ tag }}_end:
{% endmacro %}

    SET LR0 CR0 ; SET LR3 CR0 ;;
    SET LR13 CR0 ;;
plane:
    SET LR12 LR13 ; SET LR10 CR0 ;;
full:
    {{ tile('full', cr.ds_pair ~ '.H', 'LR7') }}
    ADD LR12 LR12 LR14 ; INC LR10 1 ;;
    ADD LR11 LR10 CR1 ;;
    BLT.S LR11 {{ cr.out_chunks }} full ;;
tail:
    {{ tile('tail', cr.ds_pair ~ '.L', cr.tail_last) }}
    ADD LR13 LR13 {{ cr.plane_rows }} ; ADD LR3 LR3 LR15 ;;
    BLT.S LR13 {{ cr.rows }} plane ;;
    HALT ;;
