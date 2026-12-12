{% set qi = cr.qf_in0 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set full = cr.full ~ '.L' %}
{% set one = cr.full ~ '.H' %}
{% set tail = cr.tail ~ '.L' %}
{% set dx = cr.denoms ~ '.L' %}
{% set dy = cr.denoms ~ '.H' %}
{% set sx = cr.steps ~ '.L' %}
{% set sy = cr.steps ~ '.H' %}
{% set pi = cr.pitch ~ '.L' %}
{% set po = cr.pitch ~ '.H' %}
{% set act = act_out0 | default('identity') %}
{% macro init(reg,n) %}
    SET {{reg}} CR0 ;;
{% for j in range(17,-1,-1) %}
{% if n >= 2 ** j %}
{% if n >= 2 ** (j+1) %}
    ADD {{reg}} {{reg}} {{reg}} ;;
{% endif %}
{% if (n//(2**j))%2 %}
    INC {{reg}} 1 ;;
{% endif %}
{% endif %}
{% endfor %}
{% endmacro %}

{% macro bank(label,den,gain) %}
    SET LR1 LR3 ; ADD LR2 LR3 {{den}} ; MULT.VE LR0 CR0 0 LR0 {{full}} {{qi}} ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE identity {{full}} {{qi}} {{cr.coeff}} LR1 ;;
    INC LR1 1 ;;
{{label}}:
    MULT.VE LR0 {{gain}} 0 LR0 {{full}} {{qi}} ; ACC.ADD ; ACTIVATE.QUANTIZE identity {{full}} {{qi}} {{cr.coeff}} LR1 ;;
    INC LR1 1 ; BLT.S LR1 LR2 {{label}} ;;
{% endmacro %}

{% macro split(ds) %}
    ACTIVATE.QUANTIZE identity {{ds}} {{qi}} {{cr.work}} LR5 ;;
    LD.MULT.CYCLIC LR5 {{cr.work}} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{full}} {{qi}} ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{ds}} {{qi}} {{cr.work}} LR12 ; INC LR5 1 ;;
    INC LR12 1 ;;
{% endmacro %}

{% for i in range(5) %}
    {% if i %}INC LR1 1 ; {% endif %}LD.LUT {{i}} {{cr.lut_exp2}} LR1 ;;
{% endfor %}
    MULT.VE LR0 CR0 0 LR0 {{full}} {{qi}} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE exp2 {{full}} {{qi}} {{cr.coeff}} LR0 ;;
    LD.MULT R0 LR0 {{cr.coeff}} ; SET LR3 CR0 ;;
{{ bank('weights_x',dx,cr.gx) }}
    ADD LR3 LR0 {{dx}} ;;
    INC LR3 1 ;;
{{ bank('weights_y',dy,cr.gy) }}
    SET LR1 CR0 ; SET LR13 CR0 ;;
channel:
    {# Each channel starts at its own sequence of four-height groups. #}
    {{ init('LR1',in0_d1) }}
    SUB LR1 LR1 LR15 ; SET LR13 CR0 ;;
    SET LR2 LR1 ; BEQ LR1 CR0 input_plane_ready ;;
input_plane:
    ADD LR13 LR13 {{pi}} ; DEC LR2 1 ; BNE LR2 CR1 input_plane ;;
input_plane_ready:
{% macro chunk_base(reg,chunks) %}
{% if chunks > 1 %}
    SET LR2 {{reg}} ;;
{% for i in range(chunks-1) %}
    ADD {{reg}} {{reg}} LR2 ;;
{% endfor %}
{% endif %}
{% endmacro %}
    {{ chunk_base('LR1',(out0_d3+127)//128) }}
    SET LR5 CR0 ; SET LR3 CR0 ;;
    {{ init('LR12',in0_d2 * ((out0_d3+127)//128)) }}
    {{ init('LR4',in0_d2) }}
horizontal:
    {# Walk up to three slots from the group base to the current input row. #}
    SET LR6 CR0 ; SET LR7 CR0 ; SET LR8 LR13 ;;
    SET LR2 LR3 ; BEQ LR3 CR0 input_row_ready ;;
input_slot:
    INC LR8 {{in0_d3//128}} ; INC LR7 {{in0_d3%128}} ;;
    BLT.S LR7 {{cr.tail}}.H input_slot_next ;;
    SUB LR7 LR7 {{cr.tail}}.H ; INC LR8 1 ;;
input_slot_next:
    DEC LR2 1 ; BNE LR2 CR1 input_slot ;;
input_row_ready:
    LD.MULT R0 LR8 {{cr.in0}} ;;
    SET LR9 CR0 ;;
    {{ init('LR10',out0_d3) }}
x:
    SET LR11 {{dx}} ; SET LR14 LR7 ;;
    SUB LR11 LR11 LR6 ; LD.MULT.CYCLIC LR11 {{cr.coeff}} LR0 ; INC.MODP2 LR14 CR1 7 ;;
    MULT.RC.VE LR0 LR7 0 LR0 {{full}} {{qi}} ; AGG.SUM.FIRST LR9 {{one}} ; LD.MULT.CYCLIC LR6 {{cr.coeff}} LR0 ; BEQ LR6 CR0 pixel_done ;;
    BNE LR14 CR0 right_same ;;
    SET LR11 LR8 ;;
    INC LR11 1 ; LD.MULT R0 LR11 {{cr.in0}} ;;
    MULT.RC.VE LR0 LR14 0 LR0 {{full}} {{qi}} ; AGG.SUM LR9 {{one}} ; LD.MULT R0 LR8 {{cr.in0}} ; B pixel_done ;;
right_same:
    MULT.RC.VE LR0 LR14 0 LR0 {{full}} {{qi}} ; AGG.SUM LR9 {{one}} ;;
pixel_done:
    DEC LR10 1 ; INC LR9 1 ; ADD LR6 LR6 {{sx}} ; BEQ LR10 CR1 end_horizontal ;;
    BNE LR9 {{cr.tail}}.H x_carry ;;
    {{ split(full) }}
    SET LR9 CR0 ;;
x_carry:
    BLT.S LR6 {{dx}} x ;;
    SUB LR6 LR6 {{dx}} ; INC.MODP2 LR7 CR1 7 ;;
    BNE LR7 CR0 x_carry ;;
    INC LR8 1 ; LD.MULT R0 LR8 {{cr.in0}} ; B x_carry ;;
end_horizontal:
    {{ split(tail) }}
    DEC LR4 1 ; INC.MODP2 LR3 CR1 2 ; BEQ LR4 CR1 end_plane ;;
    BNE LR3 CR0 horizontal ;;
    INC LR13 {{group_rows}} ; B horizontal ;;

end_plane:
    SET LR2 CR0 ; SET LR3 CR0 ;;
    SET LR12 LR5 ;;
    {{ init('LR13',(in0_d1-1)*((out0_d3+127)//128)+1) }}
    {{ init('LR4',out0_d2) }}
y:
    ADD LR5 LR0 {{dx}} ; SET LR8 LR2 ; SET LR9 {{po}} ;;
    INC LR5 1 ;;
    ADD LR7 LR5 {{dy}} ; ADD LR6 LR5 LR3 ;;
    SUB LR7 LR7 LR3 ;;
vertical:
    LD.MULT.CYCLIC LR8 {{cr.work}} LR0 ; ADD LR14 LR8 LR12 ; DEC LR9 1 ;;
    LD.MULT R0 LR7 {{cr.coeff}} ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{full}} {{qi}} ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR14 {{cr.work}} LR0 ; ADD LR11 LR8 {{po}} ; BEQ LR3 CR0 vertical_edge ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{full}} {{qi}} ; ACC.ADD ; LD.MULT.CYCLIC LR11 {{cr.work}} LR0 ; ADD LR14 LR11 LR12 ;;
    LD.MULT R0 LR6 {{cr.coeff}} ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{full}} {{qi}} ; ACC.ADD ; LD.MULT.CYCLIC LR14 {{cr.work}} LR0 ;;
vertical_edge:
    MULT.RC.VE LR0 LR0 0 LR0 {{full}} {{qi}} ; ACC.ADD ; BEQ LR9 CR0 last_chunk ;;
    ACTIVATE.QUANTIZE {{act}} {{full}} {{qo}} {{cr.out0}} LR1 ;;
    INC LR1 1 ; INC LR8 1 ; B vertical ;;
last_chunk:
    ACTIVATE.QUANTIZE {{act}} {{tail}} {{qo}} {{cr.out0}} LR1 ;;
    ADD LR1 LR1 LR13 ; DEC LR4 1 ; ADD LR3 LR3 {{sy}} ; BEQ LR4 CR1 end_channel ;;
y_carry:
    BLT.S LR3 {{dy}} y ;;
    SUB LR3 LR3 {{dy}} ; ADD LR2 LR2 {{po}} ; B y_carry ;;
end_channel:
    DEC LR15 1 ; BNE LR15 CR1 channel ;;
    HALT ;;
