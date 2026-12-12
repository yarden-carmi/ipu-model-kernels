{% set iq = cr.qf_in0 ~ '.L' %}
{% set oq = cr.qf_out0 ~ '.L' %}
{% set ds = cr.body ~ '.L' %}
{% macro number(r,n) %}
    SET {{r}} CR0 ;;
{% for bit in range(n.bit_length()-1,-1,-1) %}
{% if not loop.first %}    ADD {{r}} {{r}} {{r}} ;; {% endif %}
{% if (n // 2**bit) % 2 %}    INC {{r}} 1 ;; {% endif %}
{% endfor %}
{% endmacro %}
{% macro multiply(lane, setup='', final='') %}
    LD.MULT.CYCLIC LR3 {{cr.w}} LR0 ; INC LR3 1{% if setup %} ; {{setup}}{% endif %} ;;
    MULT.RC.VE LR0 {{lane}} 0 LR0 {{ds}} {{iq}} ; ACC.ADD ; LD.MULT.CYCLIC LR3 {{cr.w}} LR0 ; INC LR3 1 ;;
    MULT.RC.VE LR0 {{lane}} 0 LR0 {{ds}} {{iq}} ; ACC.ADD{% if final %} ; {{final}}{% endif %} ;;
{% endmacro %}
    SET LR13 CR0 ; SET LR15 CR0 ;;
    DEC LR15 1 ;;
batch:
    SET LR5 CR0 ;;
group:
    SET LR9 CR0 ; SET LR7 CR0 ; SET LR11 CR0 ;;
    SET LR4 LR5 ; SET LR6 LR13 ;;
    BEQ LR6 CR0 batch_offset_done ;;
batch_offset:
    ADD LR9 LR9 LR14 ; ADD LR4 LR4 {{cr.groups}} ; DEC LR6 1 ; BNE LR6 CR1 batch_offset ;;
batch_offset_done:
    {{ number('LR10', in0_d1 // 128) }}
    ADD LR10 LR10 LR9 ;;
    {{ number('LR8', in0_d1 % 128) }}
pixel:
    SET LR3 LR15 ; SET LR2 LR9 ;;
    LD.MULT R0 LR3 {{cr.w}} ; INC LR3 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{iq}} ; ACC.ADD.FIRST ;;
    {{ number('LR6', k // 2) }}
{% if k // 2 %}
pair:
    LD.MULT R0 LR2 {{cr.in0}} ; ADD LR12 LR2 LR10 ;;
    {{ multiply('LR7', 'SUB LR12 LR12 LR9') }}
    LD.MULT R0 LR12 {{cr.in0}} ;;
    {{ multiply('LR8', '', 'ADD LR2 LR2 ' ~ cr.plane ~ ' ; DEC LR6 1 ; BNE LR6 CR1 pair') }}
{% endif %}
{% if k % 2 %}
    LD.MULT R0 LR2 {{cr.in0}} ;;
    {{ multiply('LR7') }}
{% endif %}
{% if n % 128 %}
    {{ number('LR12', (n + 127) // 128 - 1) }}
    BNE LR5 LR12 store_full ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.tail}}.L {{oq}} {{cr.out0}} LR4 ; B stored ;;
store_full:
{% endif %}
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{ds}} {{oq}} {{cr.out0}} LR4 ;;
stored:
    ADD LR4 LR4 {{cr.output_step}} ; INC LR11 1 ; INC LR7 1 ;;
    INC LR8 1 ;;
    {{ number('LR12', 128) }}
    BNE LR7 LR12 first_ok ;; SET LR7 CR0 ; INC LR9 1 ;;
first_ok:
    BNE LR8 LR12 second_ok ;; SET LR8 CR0 ; INC LR10 1 ;;
second_ok:
    BLT.S LR11 {{cr.height}} pixel ;;
    SET LR15 LR3 ; INC LR5 1 ;;
    BLT.S LR5 {{cr.groups}} group ;;
    INC LR13 1 ; SET LR15 CR0 ;;
    DEC LR15 1 ;;
    BLT.S LR13 {{cr.in0_d0}} batch ;;
    HALT ;;
