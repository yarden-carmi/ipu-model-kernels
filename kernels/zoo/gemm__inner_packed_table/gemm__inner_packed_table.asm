{% set iq = cr.qf_in0 ~ '.L' %}
{% set oq = cr.qf_out0 ~ '.L' %}
{% set full = cr.ds0 ~ '.L' %}
{% set tail = cr.ds0 ~ '.H' %}
{% macro imm(r, value) %}
    SET {{r}} CR0 ;;
    {% for bit in range(value.bit_length() - 1, -1, -1) %}
    {% if not loop.first %}ADD {{r}} {{r}} {{r}} ;;{% endif %}
    {% if (value // 2**bit) % 2 %}INC {{r}} 1 ;;{% endif %}
    {% endfor %}
{% endmacro %}
{# Retain the seed's digit MAC, exchanging the vector and scalar operands.
   LR2 points one weight row ahead; LR6 selects the token's current feature. #}
{% macro mac(src, op='ADD', extra='') %}
    MULT.RC.VE LR0 {{src}} 0 LR0 {{full}} {{iq}} ; ACC.{{op}} ; INC LR2 1 ; LD.MULT.CYCLIC LR2 {{cr.w}} LR0 {{extra}} ;;
{% endmacro %}
{% macro tap(last='', shadow=false) %}
    {% for d in range(4) %}
    {{mac('LR15' if loop.last and shadow else 'LR6', 'ADD', last if loop.last else '')}}
    {% endfor %}
{% endmacro %}
{% macro store(ds) %}
    ACTIVATE.QUANTIZE generic {{ds}} {{oq}} {{cr.out0}} LR3 ;;
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR5 CR0 ;;
    SET LR7 CR0 ; LD.LUT 0 {{cr.lut}} LR7 ;;
{% for i in range(1, 5) %}
    INC LR7 1 ; LD.LUT {{i}} {{cr.lut}} LR7 ;;
{% endfor %}
    {{imm('LR12', 127)}}
tile:
    SET LR3 LR1 ; SET LR13 CR0 ;;
    {{imm('LR14', in0_d0)}}
batch:
    SET LR4 LR13 ; SET LR6 CR0 ;;
    {{imm('LR11', in0_d1)}}
token:
    SET LR2 LR5 ; LD.MULT.CYCLIC LR2 {{cr.w}} LR0 ;;
    LD.MULT R0 LR4 {{cr.in0}} ;;
    {% for d in range(4) %}{{mac('CR1', 'ADD.FIRST' if loop.first else 'ADD')}}{% endfor %}
{% if k % 128 == 0 %}
    {{imm('LR8', k // 128)}}
chunk:
    SET LR6 CR0 ;;
feature:
    {{tap('; SET LR15 LR6 ; INC LR6 1 ; BLT.S LR6 LR12 feature', true)}}
    INC LR4 1 ; DEC LR8 1 ; BEQ LR8 CR1 product_done ;;
    LD.MULT R0 LR4 {{cr.in0}} ; B chunk ;;
{% else %}
    {{imm('LR9', k)}}
feature:
    {{tap('; DEC LR9 1 ; BNE LR6 LR12 same_row')}}
    INC LR4 1 ; SET LR6 CR0 ; BEQ LR9 CR0 product_done ;;
    LD.MULT R0 LR4 {{cr.in0}} ; B feature ;;
same_row:
    INC LR6 1 ; BNE LR9 CR0 feature ;;
{% endif %}
product_done:
    LD.MULT R0 LR0 {{cr.bounds}} ;;
    MULT.VE LR0 CR1 0 LR0 {{full}} {{iq}} ; ACC.MAX {% if act_out0 == 'hardsigmoid' %}; LD.MULT R0 CR1 {{cr.bounds}}{% endif %} ;;
{% if act_out0 == 'hardsigmoid' %}
    MULT.VE LR0 CR1 0 LR0 {{full}} {{iq}} ; ACC.MIN ;;
{% endif %}
{% if n % 128 and n > 128 %}
    BEQ LR1 {{cr.last_tile}} tail_tile ;;
    {{store(full)}}
    B stored ;;
tail_tile:
    {{store(tail)}}
stored:
{% else %}
    {{store(tail if n % 128 else full)}}
{% endif %}
    ADD LR3 LR3 {{cr.tiles}} ; DEC LR11 1 ; BNE LR11 CR1 token ;;
    ADD LR13 LR13 {{cr.batchstep}} ; DEC LR14 1 ; BNE LR14 CR1 batch ;;
    ADD LR5 LR5 {{cr.wstep}} ; INC LR1 1 ; BLT.S LR1 {{cr.last_tile}} tile ;;
    HALT ;;
