{# Height runs along each input scan; four output columns form a pack. #}
{% set ih, iw, oh, ow = in0_d2, in0_d3, out0_d2, out0_d3 %}
{% set pitch = (ih + 127) // 128 %}
{% set vec = stride == 1 and ih == oh and oh in [16,32,64,128] and ow % 4 == 0 %}
{% set wide = stride == 2 and ih == 256 and oh*2 == ih and kh == 3 and padding == 1 %}
{% set iq, oq = cr.tensor_qf ~ '.L', cr.tensor_qf ~ '.H' %}
{% set ds, one = cr.data_sizes ~ '.L', cr.data_sizes ~ '.H' %}
{% set samples = 16 %}
{% macro shift(r,n) %}
{% for j in range((n|abs + 254)//255) %}
    {{'INC' if n > 0 else 'DEC'}} {{r}} {{[255,n|abs-255*j]|min}} ;;
{% endfor %}
{% endmacro %}
{% macro number(r,n) %}
    SET {{r}} CR0 ;;
{% for b in range(23,-1,-1) if n >= 2**b %}
    {% if n >= 2**(b+1) %}ADD {{r}} {{r}} {{r}} ;;{% endif %}
    {% if (n//2**b)%2 %}INC {{r}} 1 ;;{% endif %}
{% endfor %}
{% endmacro %}

{# The seed's sub-bin LUT sweep: clamp the asymptotic negative tail,
   evaluate the table at centered offsets, then average the stored samples. #}
{% macro activate() %}
    SET LR10 CR0 ; SET LR11 CR0 ; SET LR12 CR0 ; LD.MULT R0 LR0 {{cr.weights}} ;;
    MULT.VE LR0 CR1 6 LR0 {{ds}} {{iq}} ; ACC.MAX ; INC LR11 1 ; LD.MULT R0 LR11 {{cr.weights}} ;;
    MULT.VE LR0 CR1 6 LR0 {{ds}} {{iq}} ; ACC.ADD ; INC LR11 1 ; LD.MULT R0 LR11 {{cr.weights}}
        ; ACTIVATE.QUANTIZE generic {{ds}} {{oq}} {{cr.samples}} LR0 ; INC LR12 {{samples-2}} ;;
sample:
    MULT.VE LR0 CR1 6 LR0 {{ds}} {{iq}} ; ACC.ADD ; INC LR10 1
        ; ACTIVATE.QUANTIZE generic {{ds}} {{oq}} {{cr.samples}} LR10 ; BLT.S LR10 LR12 sample ;;
    INC LR11 1 ; SET LR10 CR0 ; LD.MULT R0 LR11 {{cr.weights}} ;;
    LD.MULT.CYCLIC LR10 {{cr.samples}} LR0 ;;
    MULT.RC.VE LR0 LR0 6 LR0 {{ds}} {{oq}} ; ACC.ADD.FIRST ; INC LR10 1 ; LD.MULT.CYCLIC LR10 {{cr.samples}} LR0 ;;
sum:
    MULT.RC.VE LR0 LR0 6 LR0 {{ds}} {{oq}} ; ACC.ADD ; INC LR10 1 ; LD.MULT.CYCLIC LR10 {{cr.samples}} LR0 ; BLT.S LR10 LR12 sum ;;
    MULT.RC.VE LR0 LR0 6 LR0 {{ds}} {{oq}} ; ACC.ADD ;;
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR15 CR0 ; SET LR3 CR0 ; SET LR4 CR0 ;;
    DEC LR15 1 ; INC LR2 4 ;;
{% for i in range(5) %}
    LD.LUT {{i}} {{cr.lut}} LR15 ; INC LR15 1 ;;
{% endfor %}
channel:
    SET LR5 CR0 ; SET LR6 CR0 ;;
row:
{% if vec or wide %}
    SET LR9 LR2 ; LD.MULT R0 LR9 {{cr.weights}} ;;
{% for d in range(4) %}
    MULT.VE LR0 CR1 6 LR0 {{ds}} {{iq}} ; ACC.ADD{{'.FIRST' if loop.first else ''}}
        {% if not loop.last %}; INC LR9 1 ; LD.MULT R0 LR9 {{cr.weights}}{% endif %} ;;
{% endfor %}
{% set m = 1 if wide else [4,128//oh]|min %}
{% for p in range(m) %}
    SET LR8 LR3 ; SET LR9 LR2 ; SET LR13 {{cr.counts}}.H ;;
    INC LR9 4 ;;
{% if wide %}
    LD.MASK LR6 {{cr.masks}} ;;
{% else %}
    {{number('LR14',p)}}
    LD.MASK LR14 {{cr.masks}} ;;
{% endif %}
vector_channel_{{p}}:
    SET LR10 LR5 ;;
{% if wide %}    ADD LR10 LR10 LR10 ;;{% endif %}
    {{shift('LR10',p-padding)}}
    {{number('LR15',kw-1)}}
vector_column_{{p}}:
    BLT.S LR10 CR0 vector_skip_{{p}} ;;
    BGE.S LR10 {{cr.input_dims}}.H vector_skip_{{p}} ;;
{% if wide %}
    ADD LR11 LR8 LR10 ;;
    ADD LR11 LR11 LR10 ;;
    BZ LR6 wide_load ;;
    LD.MULT.CYCLIC LR11 {{cr.in0}} LR0 ;;
    INC LR11 1 ;;
wide_load:
    LD.MULT.CYCLIC LR11 {{cr.in0}} LR13 ;;
{% else %}
    ADD LR11 LR8 LR10 ; LD.MULT.CYCLIC LR11 {{cr.in0}} LR13 ;;
{% endif %}
    SET LR12 {{cr.counts}}.H ;;
    {{shift('LR12',-p*oh-padding)}}
{% for y in range(kh) %}
    {{number('LR14',[0,1,2,3,13][y])}}
    LD.MULT R0 LR9 {{cr.weights}} ;;
{% for d in range(4) %}
    MULT.RC.VE LR12 LR14 {{y}} LR0 {{ds}} {{iq}} ; ACC.ADD {% if not loop.last %}; INC LR9 1{% endif %}
        {% if d == 0 and y > 0 %}; INC LR12 1{% endif %}
        {% if not loop.last %}; LD.MULT R0 LR9 {{cr.weights}}{% endif %}
        {% if loop.last %}; {{'INC' if y == kh-1 else 'DEC'}} LR9 {{1 if y == kh-1 else 3}}{% endif %} ;;
{% endfor %}
{% endfor %}
    B vector_next_{{p}} ;;
vector_skip_{{p}}:
    INC LR9 4 ;;
vector_next_{{p}}:
    INC LR10 1 ; DEC LR15 1 ; BLT.S CR0 LR15 vector_column_{{p}} ;;
    ADD LR8 LR8 {{cr.plane}} ; ADD LR14 LR3 {{cr.groupstep}} ;;
    BLT.S LR8 LR14 vector_channel_{{p}} ;;
{% endfor %}
    {{activate()}}
{% if wide %}
    {{number('LR14',16)}}
    ADD LR14 LR14 LR6 ;;
    ACTIVATE.QUANTIZE identity {{ds}} {{oq}} {{cr.samples}} LR14 ;;
    BNZ LR6 wide_pack ;;
    INC LR6 1 ; B row ;;
wide_pack:
    SET LR13 {{cr.counts}}.H ;;
    LD.MULT.CYCLIC LR14 {{cr.samples}} LR13 ;;
    LD.MULT.CYCLIC LR14 {{cr.samples}} LR0 ; DEC LR14 1 ;;
    MULT.RC.VE LR0 CR1 6 LR0 {{ds}} {{oq}} ; ACC.STRIDE 64 on off LR0 ; SET LR12 CR1 ;;
    MULT.RC.VE LR13 CR1 6 LR0 {{ds}} {{oq}} ; ACC.STRIDE 64 on off LR12 ; INC LR12 1 ; SET LR6 CR0 ;;
{% endif %}
    ACTIVATE.QUANTIZE identity {{ds}} {{oq}} {{cr.out0}} LR1 ; INC LR5 {{m}} ;;
    INC LR1 1 ;;
    BLT.S LR5 {{cr.output_dims}}.H row ;;
{% else %}
    MULT.EE LR0 CR0 0 LR0 {{ds}} {{iq}} ; ACC.ADD.FIRST ; SET LR7 CR0 ;;
pixel:
    SET LR9 LR2 ; LD.MULT R0 LR9 {{cr.weights}} ; SET LR8 LR3 ;;
{% for d in range(4) %}
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{iq}} ; AGG.SUM LR7 {{one}} ; INC LR9 1
        {% if not loop.last %}; LD.MULT R0 LR9 {{cr.weights}}{% endif %} ;;
{% endfor %}
scalar_channel:
    SET LR10 LR5 ;;
{% if stride == 2 %}    ADD LR10 LR10 LR10 ;;{% endif %}
    {{shift('LR10',-padding)}}
scalar_column:
    BLT.S LR10 CR0 scalar_skip_column ;;
    BGE.S LR10 {{cr.input_dims}}.H scalar_skip_column ;;
    LD.MULT.CYCLIC LR9 {{cr.weights}} LR0 ; SET LR15 CR0 ;;
{% for d in range(1,4) %}
    INC LR9 1 ; LD.MULT.CYCLIC LR9 {{cr.weights}} LR15 ; INC LR15 128 ;;
{% endfor %}
    SET LR11 LR6 ;;
{% if stride == 2 %}    ADD LR11 LR11 LR11 ;;{% endif %}
    {{shift('LR11',-padding)}}
{% for y in range(kh) %}
    BLT.S LR11 CR0 scalar_skip_y{{y}} ;;
    BGE.S LR11 {{cr.input_dims}}.L scalar_skip_y{{y}} ;;
    SET LR12 LR8 ; SET LR13 LR11 ; SET LR14 LR10 ;;
{% for b in range(6) %}
    {% if (pitch//2**b)%2 %}ADD LR12 LR12 LR14 ;;{% endif %}
    {% if pitch >= 2**(b+1) %}ADD LR14 LR14 LR14 ;;{% endif %}
{% endfor %}
{% if pitch == 2 %}
    BLT.S LR13 {{cr.counts}}.H scalar_load{{y}} ;;
    DEC LR13 128 ; INC LR12 1 ;;
scalar_load{{y}}:
{% elif pitch > 2 %}
scalar_div{{y}}:
    BLT.S LR13 {{cr.counts}}.H scalar_load{{y}} ;;
    DEC LR13 128 ; INC LR12 1 ; B scalar_div{{y}} ;;
scalar_load{{y}}:
{% endif %}
    INC LR13 128 ; LD.MULT R1 LR12 {{cr.in0}} ; SET LR15 CR0 ;;
    {{shift('LR15',[0,1,2,3,13][y])}}
{% for d in range(4) %}
    MULT.RC.VE LR15 LR13 0 LR0 {{ds}} {{iq}} ; AGG.SUM LR7 {{one}}
        {% if not loop.first %}; INC LR15 128{% endif %} ;;
{% endfor %}
scalar_skip_y{{y}}:
    INC LR11 1 ;;
{% endfor %}
    INC LR9 1 ; B scalar_next_column ;;
scalar_skip_column:
    INC LR9 4 ;;
scalar_next_column:
    INC LR10 1 ; SET LR15 LR5 ;;
{% if stride == 2 %}    ADD LR15 LR15 LR15 ;;{% endif %}
    {{shift('LR15',kw-padding)}}
    BLT.S LR10 LR15 scalar_column ;;
    ADD LR8 LR8 {{cr.plane}} ; ADD LR14 LR3 {{cr.groupstep}} ;;
    BLT.S LR8 LR14 scalar_channel ;;
    INC LR6 1 ; INC LR7 1 ;;
    BLT.S LR6 {{cr.output_dims}}.L pixel_continue ;;
    SET LR6 CR0 ; INC LR5 1 ;;
    BGE.S LR5 {{cr.output_dims}}.H flush ;;
    SET LR14 LR5 ;;
    INC.MODP2 LR14 LR0 2 ;;
    BZ LR14 flush ;;
pixel_continue:
    BLT.S LR7 {{cr.counts}}.H pixel ;;
flush:
    {{activate()}}
    ACTIVATE.QUANTIZE identity {{ds}} {{oq}} {{cr.out0}} LR1 ;;
    INC LR1 1 ;;
    BLT.S LR5 {{cr.output_dims}}.H row ;;
{% set extra = (4*oh+127)//128 - (((ow-1)%4+1)*oh+127)//128 %}
{% if extra %}
    MULT.EE LR0 CR0 0 LR0 {{ds}} {{iq}} ; ACC.ADD.FIRST ;;
    {{number('LR14',extra-1)}}
empty:
    ACTIVATE.QUANTIZE identity {{ds}} {{oq}} {{cr.out0}} LR1 ;;
    INC LR1 1 ; DEC LR14 1 ; BLT.S CR0 LR14 empty ;;
{% endif %}
{% endif %}
    ADD LR2 LR2 {{cr.record}} ; INC LR4 1 ;;
    BLT.S LR4 {{cr.counts}}.L channel ;;
    SET LR4 CR0 ; ADD LR3 LR3 {{cr.groupstep}} ;;
    {{number('LR15',iw*pitch*cin)}}
    BLT.S LR3 LR15 channel ;;
    HALT ;;
