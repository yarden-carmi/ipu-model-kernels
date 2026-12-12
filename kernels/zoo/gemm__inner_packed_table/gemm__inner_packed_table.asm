{% set iq = cr.qf_in0 ~ '.L' %}
{% set oq = cr.qf_out0 ~ '.L' %}
{% set ds = cr.full ~ '.L' %}
{% macro mac(scalar, op='ACC.ADD') -%}
    MULT.RC.VE LR0 {{ scalar }} 0 LR0 {{ ds }} {{ iq }} ; {{ op }}
{%- endmacro %}
{% macro store(size) -%}
    ACTIVATE.QUANTIZE generic {{ size }} {{ oq }} {{ cr.out0 }} LR3
{%- endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ;;
    SET LR4 CR0 ; SET LR6 CR0 ; SET LR7 CR0 ;;
    DEC LR1 1 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.lut }} LR1 ; INC LR1 1 ;;
{% endfor %}
batch:
    SET LR5 CR0 ;;
pixel:
    SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR1 1 ; DEC LR2 1 ;;
tile:
    SET LR8 LR7 ; SET LR9 LR6 ; ADD LR10 LR7 {{ cr.k }} ;;
    INC LR2 1 ; LD.MULT.CYCLIC LR2 {{ cr.b }} LR0 ;;
{% for i in range(3) %}
    {{ mac('CR1', 'ACC.ADD.FIRST' if loop.first else 'ACC.ADD') }} ;
    {% if not loop.last %}INC LR2 1 ; LD.MULT.CYCLIC LR2 {{ cr.b }} LR0{% else %}INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.w }} LR0{% endif %} ;;
{% endfor %}
segment:
    {# Consume only the part of this physical row belonging to the token. #}
    SET LR11 LR10 ; LD.MULT R0 LR9 {{ cr.in0 }} ; BLT.S LR10 {{ cr.width }} bound ;;
    SET LR11 {{ cr.width }} ;;
bound:
    DEC LR11 1 ;;
tap:
    {# Keep the old scalar index for MULT; the branch also sees the old counter. #}
    {{ mac('LR12') }} ; SET LR12 LR8 ; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.w }} LR0 ; INC LR8 1 ; BLT.S LR8 LR11 tap ;;
    BEQ LR8 LR10 activate ;;
    SET LR8 CR0 ; INC LR9 1 ; SUB LR10 LR10 {{ cr.width }} ; B segment ;;
activate:
    {# GELU tends to zero on the negative side and to identity on the positive side. #}
    DEC LR1 1 ; LD.MULT R0 LR0 {{ cr.neg }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.MAX ; BEQ LR2 {{ cr.bias_end }} last_tile ;;
    {{ store(ds) }} ;;
    INC LR3 1 ; B tile ;;
last_tile:
    {{ store(cr.tail ~ '.L') }} ;;
    INC LR3 1 ; INC LR5 1 ;;
    SET LR6 LR9 ; SET LR7 LR8 ; BLT.S LR8 {{ cr.width }} next_pixel ;;
    SET LR7 CR0 ; INC LR6 1 ;;
next_pixel:
    BLT.S LR5 {{ cr.in0_d1 }} pixel ;;
    INC LR4 1 ;;
    BEQ LR4 LR15 done ;;
    ADD LR6 LR6 LR13 ; ADD LR7 LR7 LR14 ;;
    BLT.S LR7 {{ cr.width }} batch ;;
    SUB LR7 LR7 {{ cr.width }} ; INC LR6 1 ; B batch ;;
done:
    HALT ;;
