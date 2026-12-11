{% macro planes(scalar, first=false, advance=false) %}
{% for p in range(2) %}
    MULT.RC.VE LR0 {{ scalar }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{% if first and p == 0 %}.FIRST{% endif %} ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1{% if advance and p == 0 %} ; ADD LR6 LR6 LR12{% endif %}{% if advance and p == 1 %} ; ADD LR2 LR2 {{ cr.advance }}{% if (m % in0_d2) % 2 %} ; BLT.S LR3 LR13 dot_toggle_even{% endif %}{% endif %} ;;
{% endfor %}
{% endmacro %}
{% macro number(r,n) %}
    SET {{ r }} CR0 ;;
{% for bit in range(n.bit_length()-1,-1,-1) %}
{% if not loop.first %}    ADD {{ r }} {{ r }} {{ r }} ;;{% endif %}
{% if (n // 2**bit) % 2 %}    INC {{ r }} 1 ;;{% endif %}
{% endfor %}
{% endmacro %}
{# Lane holds physical lane plus 128 when the packed slot is odd. #}
{% macro toggle(lane, ptr, id, branched=false) %}
{% if not branched %}
    BLT.S {{ lane }} LR13 {{ id }}_even ;;
{% endif %}
    SUB {{ lane }} {{ lane }} LR13 ; ADD {{ ptr }} {{ ptr }} {{ cr.width }} ;;
{% if in0_d1 % 128 %}
    INC {{ lane }} {{ 128 - in0_d1 % 128 }} ;;
    BLT.S {{ lane }} LR13 {{ id }}_odd_borrow ;;
    SUB {{ lane }} {{ lane }} LR13 ;;
{% endif %}
    DEC {{ ptr }} {{ in0_d1 // 128 }} ; B {{ id }}_done ;;
{% if in0_d1 % 128 %}
{{ id }}_odd_borrow:
    DEC {{ ptr }} {{ in0_d1 // 128 + 1 }} ; B {{ id }}_done ;;
{% endif %}
{{ id }}_even:
{% if in0_d1 % 128 %}
    INC {{ ptr }} {{ in0_d1 // 128 }} ; INC {{ lane }} {{ in0_d1 % 128 }} ;;
    BLT.S {{ lane }} LR13 {{ id }}_even_done ;;
    SUB {{ lane }} {{ lane }} LR13 ; INC {{ ptr }} 1 ;;
{{ id }}_even_done:
{% else %}
    INC {{ ptr }} {{ in0_d1 // 128 }} ;;
{% endif %}
    ADD {{ lane }} {{ lane }} LR13 ;;
{{ id }}_done:
{% endmacro %}
{% macro addlane(lane, ptr, amount, id) %}
{% if amount // 128 %}
    {{ number('LR1', amount // 128) }}
    ADD {{ ptr }} {{ ptr }} LR1 ;;
{% endif %}
{% if amount % 128 %}
    BLT.S {{ lane }} LR13 {{ id }}_low ;;
    SUB {{ lane }} {{ lane }} LR13 ;;
    INC {{ lane }} {{ amount % 128 }} ;;
    BLT.S {{ lane }} LR13 {{ id }}_high_ok ;;
    SUB {{ lane }} {{ lane }} LR13 ; INC {{ ptr }} 1 ;;
{{ id }}_high_ok:
    ADD {{ lane }} {{ lane }} LR13 ; B {{ id }}_done ;;
{{ id }}_low:
    INC {{ lane }} {{ amount % 128 }} ;;
    BLT.S {{ lane }} LR13 {{ id }}_done ;;
    SUB {{ lane }} {{ lane }} LR13 ; INC {{ ptr }} 1 ;;
{{ id }}_done:
    SET LR1 LR1{% if id == 'dot_add' %} ; BLT.S LR6 {{ cr.extent }} no_carry{% endif %} ;;
{% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR8 CR0 ;;
    SET LR11 CR0 ; SET LR14 CR0 ; SET LR15 {{ cr.rows }} ;;
    SET LR13 CR0 ; DEC LR5 1 ;;
    INC LR13 128 ;;
    {{ number('LR12', m % in0_d2) }}
row:
    SET LR9 {{ cr.tiles }} ; SET LR4 CR0 ;;
tile:
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ;;
    {{ planes('CR1', true) }}
    SET LR10 {{ cr.k }} ; SET LR2 LR8 ; SET LR3 LR11 ;;
    SET LR6 LR14 ;;
dot:
    LD.MULT R0 LR2 {{ cr.in0 }} ;;
    LD.MULT R1 LR2 {{ cr.in0 }} ;;
    {{ planes('LR3', advance=true) }}
{% if (m % in0_d2) % 2 %}
    {{ toggle('LR3', 'LR2', 'dot_toggle', true) }}
{% endif %}
    {{ addlane('LR3', 'LR2', m // in0_d2, 'dot_add') }}
{% if m // in0_d2 % 128 == 0 %}
    BLT.S LR6 {{ cr.extent }} no_carry ;;
{% endif %}
    SUB LR6 LR6 {{ cr.extent }} ; SUB LR2 LR2 {{ cr.span }} ;;
    {{ addlane('LR3', 'LR2', 1, 'carry_add') }}
no_carry:
    DEC LR10 1 ; BNE LR10 CR1 dot ;;
    DEC LR9 1 ;;
    BEQ LR9 CR0 last_tile ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; B tile ;;
last_tile:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ;;
    INC LR14 1 ;;
    {{ toggle('LR11', 'LR8', 'row_toggle') }}
    BLT.S LR14 {{ cr.extent }} next_row ;;
    SET LR14 CR0 ; SUB LR8 LR8 {{ cr.span }} ;;
    {{ addlane('LR11', 'LR8', 1, 'row_add') }}
next_row:
    DEC LR15 1 ;;
    BNE LR15 CR0 row ;;
    HALT ;;
