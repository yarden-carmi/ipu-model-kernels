{% set qi = cr.qf_in0 ~ '.L' %}
{% set qr = cr.qf_in1 ~ '.L' %}
{% set active = cr.active ~ '.L' %}
{% set one = cr.one ~ '.L' %}
{% set pack = 128 // in0_d3 %}
{% set groups = (in0_d2 + pack - 1) // pack %}
{% set tail = ((in0_d2 - 1) % pack + 1) * in0_d3 %}
{% macro mac(scalar, load='', control='', store='') %}
    MULT.RC.VE LR0 {{scalar}} 0 LR0 {{active}} {{qi}} ; ACC.ADD {{load}} {{control}} {{store}} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR1 1 ; SET LR3 CR0 ; SET LR11 CR0 ;;
    SET LR14 {{cr.s0_n}} ; SET LR13 {{cr.s0_k}} ;;
    DEC LR14 3 ; DEC LR13 2 ;;
group:
    SET LR4 CR0 ; SET LR5 CR0 ;;
{% if groups > 1 and tail != pack * in0_d3 %}
    BEQ LR11 {{cr.last_group}} tail_group ;;
    INC LR5 {{pack * in0_d3 - 1}} ; B pixel ;;
tail_group:
{% endif %}
    INC LR5 {{tail - 1}} ;;
pixel:
    # Gather this pixel's residual straight into the channel accumulator.
    SUB LR8 LR3 {{cr.groups}} ; SET LR9 CR0 ; SET LR7 CR0 ;;
    LD.MULT R0 LR8 {{cr.in1}} ; ADD LR8 LR8 {{cr.groups}} ; DEC LR9 1 ; SUB LR6 LR2 {{cr.groups}} ;;
{% if s0_n > 1 %}
residual:
    MULT.EE LR4 CR1 0 LR0 {{one}} {{qr}} ; AGG.SUM.FIRST LR9 {{one}} ; INC LR9 1 ; LD.MULT R0 LR8 {{cr.in1}} ; ADD LR8 LR8 {{cr.groups}} ; BLT.S LR9 LR14 residual ;;
{% endif %}
    MULT.EE LR4 CR1 0 LR0 {{one}} {{qr}} ; AGG.SUM.FIRST LR9 {{one}} ; INC LR9 1 ; LD.MULT.CYCLIC LR7 {{cr.w}} LR0 ; INC LR1 1 ; SET LR15 CR0 ;;
{% set next_w = '; LD.MULT.CYCLIC LR7 ' ~ cr.w ~ ' LR0 ; INC LR7 1' %}
{% set next_x = '; LD.MULT R0 LR6 ' ~ cr.in0 ~ ' ; ADD LR6 LR6 ' ~ cr.groups %}
{% for digit in range(2) %}
    {{ mac('CR1', next_x if loop.last else next_w) }}
{% endfor %}
    LD.MULT.CYCLIC LR7 {{cr.w}} LR0 ; INC LR7 1 ;;
{% if s0_k > 1 %}
channel:
    # One input load and two weight loads per tap; the load slot is shared.
{% for digit in range(2) %}
    {{ mac('LR4', next_x if loop.last else next_w) }}
{% endfor %}
    LD.MULT.CYCLIC LR7 {{cr.w}} LR0 ; INC LR7 1 ; INC LR15 1 ; BLT.S LR15 LR13 channel ;;
{% endif %}
    {{ mac('LR4', next_w) }}
    {{ mac('LR4', '', '; INC LR4 1 ; BLT.S LR4 LR5 pixel', '; ACTIVATE.QUANTIZE ' ~ (act_out0 | default('identity')) ~ ' ' ~ active ~ ' ' ~ cr.qf_out0 ~ '.L ' ~ cr.out0 ~ ' LR1') }}
    BEQ LR1 {{cr.last_pixel}} done ;;
    INC LR2 1 ; INC LR3 1 ; BEQ LR11 {{cr.last_group}} batch ;;
    INC LR11 1 ; B group ;;
batch:
    # Both walks ended at the last packed row of their last channel.
    SET LR2 LR6 ; SET LR3 LR8 ; SET LR11 CR0 ;;
    INC LR2 1 ; INC LR3 1 ;;
    B group ;;
done:
    HALT ;;
