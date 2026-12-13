{% set qi = cr.qf_in0 ~ '.L' %}
{% set ds = cr.scan_sizes ~ '.L' %}
{% set packed = in0_d3 == 112 %}
{% set vector = stride == 1 and kw - 1 - padding <= 3 %}
{% set pitch = (in0_d3 + 127) // 128 %}

{# As in the seed, traverse output, tap and channel, accumulating both
   coefficient digits. On planar input the inner multiply broadcasts the
   coefficient instead of reducing channels laid out on the lanes. #}
{% macro tap(x) %}
{% set dx = x - padding %}
{% set neighbor = (packed or (pitch > 1 and dx != 0)) and vector %}
    SET LR8 LR15 ; SET LR9 LR4 ; ADD LR14 LR7 {{cr.weights_step}}.L ;;
{% if not vector %}
    {% if dx > 0 %}INC LR9 {{dx}} ;;{% elif dx < 0 %}DEC LR9 {{dx|abs}} ;;{% endif %}
    BLT.S LR9 CR0 skip_x{{x}} ;;
    BGE.S LR9 {{cr.input_hw}}.H skip_x{{x}} ;;
{% endif %}
{% if packed %}
    {# LR15 holds the first word within the channel plane, before division. #}
    ADD LR9 LR9 LR15 ; SET LR8 CR0 ;;
{% endif %}
locate_x{{x}}:
    BLT.S LR9 LR13 located_x{{x}} ;;
    DEC LR9 128 ; INC LR8 1 ; B locate_x{{x}} ;;
located_x{{x}}:
{% if vector %}
    LD.MASK LR5 {{cr.masks}} ;;
    {% if neighbor %}
    SET LR10 CR0 ;;
    {% if packed %}
    BEQ LR9 CR0 halo_x{{x}} ;;
    INC LR10 1 ;;
halo_x{{x}}:
    {# The zero-phase scanlines don't span physical rows. #}
    {% elif dx < 0 %}
    BEQ LR4 CR0 halo_x{{x}} ;;
    DEC LR10 1 ;;
halo_x{{x}}:
    ADD LR14 LR13 LR13 ;;
    ADD LR14 LR14 LR13 ;;
    {% else %}
    {% if pitch == 2 %}
    BNE LR4 CR0 halo_x{{x}} ;;
    INC LR10 1 ;;
halo_x{{x}}:
    {% endif %}
    {% endif %}
    ADD LR10 LR10 LR8 ;;
    {% endif %}
    {% if dx > 0 %}INC LR9 {{dx}} ;;{% elif dx < 0 %}DEC LR9 {{dx|abs}} ;;{% endif %}
{% else %}
    INC LR9 {{(out0_d3 + 127) // 128}} ; LD.MASK LR9 {{cr.masks}} ;;
    SET LR9 CR0 ;;
{% endif %}
    SET LR11 {{cr.channels}}.L ;;
block_x{{x}}:
    SET LR12 CR0 ; LD.MULT R0 LR7 {{cr.weights}} ;;
    INC LR7 1 ; LD.MULT R1 LR7 {{cr.weights}} ;;
{% if cin <= 128 %}
    INC LR7 1 ; INC LR12 127 ;;
{% else %}
    INC LR7 1 ;;
{% endif %}
channel_x{{x}}:
    LD.MULT.CYCLIC LR8 {{cr.in0}} LR0 {% if cin <= 128 %}; DEC LR12 127{% endif %} ;;
{% if neighbor %}
    LD.MULT.CYCLIC LR10 {{cr.in0}} {{'LR14' if dx < 0 and not packed else 'LR13'}} ;;
{% endif %}
    MULT.RC.VE LR9 LR12 {{x if vector else 0}} LR0 {{ds}} {{qi}} ; {{'ACC.ADD' if vector else 'AGG.SUM LR5 ' ~ ds}} {% if neighbor %}; ADD LR10 LR10 {{cr.input_steps}}.H{% endif %} ;;
    INC LR12 128 ; MULT.RC.VE LR9 LR12 {{x if vector else 0}} LR0 {{ds}} {{qi}} ; {{'ACC.ADD' if vector else 'AGG.SUM LR5 ' ~ ds}} ; ADD LR8 LR8 {{cr.input_steps}}.H ; DEC LR11 1 {% if cin <= 128 %}; BLT.S CR1 LR11 channel_x{{x}}{% endif %} ;;
{% if cin <= 128 %}
    {% if not vector %}B next_x{{x}} ;;{% endif %}
{% else %}
    DEC LR12 127 ; BEQ LR11 CR0 next_x{{x}} ;;
    BLT.S LR12 LR13 channel_x{{x}} ;;
    B block_x{{x}} ;;
{% endif %}
{% if not vector %}
skip_x{{x}}:
    SET LR7 LR14 ;;
{% endif %}
next_x{{x}}:
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR13 CR0 ;;
    INC LR13 128 ;;
output_channel:
    SET LR3 CR0 ;;
{% if padding %}DEC LR3 {{padding}} ;;{% endif %}
output_y:
    SET LR4 CR0 ; SET LR5 CR0 ;;
output_x:
    SET LR7 LR2 ; LD.MULT R0 LR7 {{cr.weights}} ;;
    INC LR7 1 ; MULT.EE LR0 CR1 7 LR0 {{ds}} {{qi}} ; {{'ACC.ADD.FIRST' if vector else 'AGG.SUM.FIRST LR5 ' ~ cr.scan_tail ~ '.H'}} ; LD.MULT R0 LR7 {{cr.weights}} ;;
    INC LR7 1 ; MULT.EE LR0 CR1 7 LR0 {{ds}} {{qi}} ; {{'ACC.ADD' if vector else 'AGG.SUM LR5 ' ~ cr.scan_tail ~ '.H'}} ; SET LR6 LR3 ;;
tap_y:
    BLT.S LR6 CR0 skip_y ;;
    BGE.S LR6 {{cr.input_hw}}.L skip_y ; SET LR14 LR6 ; SET LR15 CR0 ;;
{% if packed %}
group_y:
    BLT.S LR14 {{cr.scan_sizes}}.H slot_y ;;
    DEC LR14 9 ; ADD LR15 LR15 {{cr.input_steps}}.L ; B group_y ;;
slot_y:
    BEQ LR14 CR0 ready_y ;;
    DEC LR14 1 ; INC LR15 112 ; B slot_y ;;
{% else %}
address_y:
    BEQ LR14 CR0 ready_y ;;
    DEC LR14 1 ; INC LR15 {{pitch}} ; B address_y ;;
{% endif %}
ready_y:
{% for x in range(kw) %}{{tap(x)}}{% endfor %}
    B next_y ;;
skip_y:
    ADD LR7 LR7 {{cr.weights_step}}.H ;;
next_y:
    INC LR6 1 ;;
    SUB LR14 LR6 LR3 ;;
    {% if kh > 1 %}BLT.S LR14 {{cr.channels}}.H tap_y ;;{% endif %}
{% if vector %}
    INC LR4 128 ;;
    BGE.S LR4 {{cr.output_hw}}.H last_x ;;
    ACTIVATE.QUANTIZE {{act_out0}} {{ds}} {{cr.qf_out0}}.L {{cr.out0}} LR1 ; INC LR5 1 ; B advance_x ;;
advance_x:
    INC LR1 1 ; B output_x ;;
{% else %}
    INC LR4 {{stride}} ; INC LR5 1 ;;
    BGE.S LR4 {{cr.output_hw}}.H last_x ;;
    BLT.S LR5 LR13 output_x ;;
    ACTIVATE.QUANTIZE {{act_out0}} {{ds}} {{cr.qf_out0}}.L {{cr.out0}} LR1 ; SET LR5 CR0 ;;
    INC LR1 1 ; B output_x ;;
{% endif %}
last_x:
    ACTIVATE.QUANTIZE {{act_out0}} {{cr.scan_tail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR1 ; INC LR3 {{stride}} ;;
    INC LR1 1 ;;
    BLT.S LR3 {{cr.output_hw}}.L output_y ;;
    BLT.S LR1 {{cr.output_rows}} output_channel ; SET LR2 LR7 ;;
    HALT ;;
