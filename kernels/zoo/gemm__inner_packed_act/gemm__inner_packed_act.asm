{% macro mac(src, acc, extra='') %}
    MULT.RC.VE LR0 {{ src }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; {{ acc }} ; LD.MULT.CYCLIC LR8 {{ cr.coeff }} LR0 ; INC LR8 1 {{ extra }} ;;
{% endmacro %}
{% macro store(ds, extra='') %}
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 {{ extra }} ;;
{% endmacro %}
{% if n <= 128 and 1 < k <= 32 and in0_d3 > 1 and in0_d2 % (128 // in0_d3) == 0 %}
    # One output tile and complete packed strips. Keep the pixel loop on
    # the packed lane index, with a single output pointer across all strips.
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    DEC LR3 1 ; SET LR11 CR0 ;;
fast_strip:
    SET LR1 CR0 ; SET LR8 CR0 ; SUB LR5 LR2 {{ cr.pitch }} ;;
    LD.MULT.CYCLIC LR8 {{ cr.coeff }} LR0 ; SET LR4 CR0 ;;
fast_pixel:
    {{ mac('CR1', 'ACC.ADD.FIRST') }}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT R0 LR5 {{ cr.in0 }} ; ADD LR5 LR5 {{ cr.pitch }} ;;
    {% for c in range(k) %}
    LD.MULT.CYCLIC LR8 {{ cr.coeff }} LR0 ; INC LR8 1 ;;
    {{ mac('LR1', 'ACC.ADD') }}
    # The residual uses the current scalar while its load slot fetches
    # the next channel. Neither load replaces an operand of this multiply.
    MULT.RC.VE LR0 LR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD
        {%- if not loop.last %} ; LD.MULT R0 LR5 {{ cr.in0 }} ; ADD LR5 LR5 {{ cr.pitch }}
        {%- else %} ; SET LR8 CR0 ; SUB LR5 LR2 {{ cr.pitch }} ; INC LR4 1
        {%- endif %} ;;
    {% endfor %}
    {{ store(cr.last, '; SET LR1 LR4 ; LD.MULT.CYCLIC LR8 ' ~ cr.coeff ~ ' LR0 ; BLT.S LR4 ' ~ cr.packed_width ~ ' fast_pixel') }}
    BGE.S LR11 LR13 fast_next_batch ;;
    INC LR11 1 ; INC LR2 1 ; B fast_strip ;;
fast_next_batch:
    DEC LR15 1 ; SUB LR2 LR2 LR13 ; SET LR11 CR0 ;;
    ADD LR2 LR2 LR14 ; BNE LR15 CR0 fast_strip ;;
    HALT ;;
{% else %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    DEC LR3 1 ; DEC LR2 1 ;;
batch:
    SET LR1 CR0 ; SET LR9 CR0 ; SET LR11 CR0 ;;
pixel:
    SET LR8 CR0 ; SET LR6 CR0 ;;
    LD.MULT.CYCLIC LR8 {{ cr.coeff }} LR0 ;;
tile:
    ADD LR5 LR2 CR1 ; SET LR7 CR0 ;;
    {{ mac('CR1', 'ACC.ADD.FIRST') }}
    {{ mac('CR1', 'ACC.ADD') }}
channel:
    LD.MULT R0 LR5 {{ cr.in0 }} ;;
    {{ mac('LR1', 'ACC.ADD', '; INC LR7 1') }}
    {{ mac('LR1', 'ACC.ADD', '; ADD LR5 LR5 ' ~ cr.pitch ~ ' ; BLT.S LR7 ' ~ cr.k ~ ' channel') }}
    BLT.S LR6 {{ cr.full_tiles }} store_full ;;
    {{ store(cr.last) }}
    INC LR1 1 ; INC LR11 1 ;;
    BLT.S LR11 {{ cr.in0_d3 }} pixel ;;
    INC LR9 1 ; SET LR11 CR0 ;;
    BGE.S LR9 {{ cr.in0_d2 }} next_batch ;;
    BLT.S LR1 {{ cr.packed_width }} pixel ;;
    SET LR1 CR0 ; INC LR2 1 ; B pixel ;;
store_full:
    {{ store(cr.full) }}
    INC LR6 1 ; B tile ;;
next_batch:
    DEC LR15 1 ; SUB LR2 LR2 LR13 ;;
    ADD LR2 LR2 LR14 ; BNE LR15 CR0 batch ;;
    HALT ;;
{% endif %}
