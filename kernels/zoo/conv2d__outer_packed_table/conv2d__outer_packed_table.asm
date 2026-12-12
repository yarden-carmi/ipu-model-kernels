{% set ip = [1,128//in0_d2]|max %}
{% set op = 1 if out0_d3 < 14 else [1,128//out0_d3]|max %}
{% set iz = (in0_d2+127)//128 %}
{% set nb = 1+(ip+kw-2)//ip %}
{% set nz = 2 if iz > 1 and kh > 1 else 1 %}
{% set phases = ip // (2 if stride == 2 and ip % 2 == 0 else 1) %}
{% set wp = (cin//groups)*nb*nz*4 %}
{% set wy = 4+([phases,out0_d3]|min)*wp %}
{% set samples = 64 if in0_d2 < 14 else 16 %}
{% set q = cr.qf_in0 ~ '.L' %}
{% set oq = cr.qf_out0 ~ '.L' %}
{% set ds = cr.full_ds ~ '.L' %}
{# Keep both packed spatial vectors resident, and reduce only the pieces
   of each stencil that intersect the input.  The x schedule is static;
   y and channel still loop at runtime. #}
{% set ix = (in0_d3+ip-1)//ip %}
{% set resident = cin == cout == groups and iz == 1 and ix <= 2 and nb <= 2 and out0_d3 <= 24 %}
{% macro number(r,n) %}
    SET {{r}} CR0 ;;
{% if n <= 255 %}
    {% if n %}INC {{r}} {{n}} ;;{% endif %}
{% else %}
{% for b in range(31,-1,-1) %}
{% if n >= 2**b %}
    {% if n >= 2**(b+1) %}ADD {{r}} {{r}} {{r}} ;;{% endif %}
    {% if (n//2**b)%2 %}INC {{r}} 1 ;;{% endif %}
{% endif %}
{% endfor %}
{% endif %}
{% endmacro %}
{% macro step(r,n,tmp) %}
{% if n <= 255 %}INC {{r}} {{n}} ;;
{% else %}{{number(tmp,n)}} ADD {{r}} {{r}} {{tmp}} ;;
{% endif %}
{% endmacro %}

{# Each dot reduces the part of the stencil in one physical input row.
   The constant vectors encode the y position and packed-x phase. #}
{% macro block(b) %}
    SET LR11 LR8 ;;
    {% if b %}INC LR11 {{b}} ;;{% endif %}
    BLT.S LR11 CR0 skip_block_{{b}} ;;
    BGE.S LR11 {{cr.input_dims}}.L skip_block_{{b}} ;;
    {% if iz > 1 %}
    SET LR15 LR11 ; SET LR11 CR0 ;;
    {% for bit in range(6) %}
    {% if (iz//2**bit)%2 %}ADD LR11 LR11 LR15 ;;{% endif %}
    {% if iz >= 2**(bit+1) %}ADD LR15 LR15 LR15 ;;{% endif %}
    {% endfor %}
    ADD LR11 LR11 LR13 ;;
    {% endif %}
    ADD LR11 LR11 LR12 ; LD.MULT R0 LR10 {{cr.weights}} ;;
    LD.MULT.CYCLIC LR11 {{cr.in0}} LR0 ;;
    {% for z in range(nz) %}
    {% if z %}
    SET LR15 LR13 ;;
    INC LR15 1 ; INC LR11 1 ;;
    BGE.S LR15 {{cr.input_dims}}.H skip_z_{{b}} ; LD.MULT R0 LR10 {{cr.weights}} ;;
    LD.MULT.CYCLIC LR11 {{cr.in0}} LR0 ;;
    {% endif %}
    {% for d in range(4) %}
    MULT.RC.VV LR0 R0 0 LR0 {{ds}} {{q}} ; AGG.SUM LR7 {{ds}} ; INC LR10 1 {% if not loop.last %}; LD.MULT R0 LR10 {{cr.weights}}{% endif %} ;;
    {% endfor %}
    {% endfor %}
    B block_end_{{b}} ;;
skip_block_{{b}}:
    INC LR10 {{4*nz}} ; B block_end_{{b}} ;;
    {% if nz > 1 %}
skip_z_{{b}}:
    INC LR10 4 ;;
    {% endif %}
block_end_{{b}}:
    NOP ;;
{% endmacro %}

{% macro resident_dot(slot) %}
    LD.MULT R0 LR10 {{cr.weights}} ;;
{% for d in range(4) %}
    MULT.RC.VV {{slot}} R0 0 LR0 {{ds}} {{q}} ; AGG.SUM LR7 {{ds}} {% if not loop.last %}; INC LR10 1 ; LD.MULT R0 LR10 {{cr.weights}}{% endif %} ;;
{% endfor %}
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR15 CR0 ;;
    INC LR2 8 ; DEC LR15 1 ;;
{% for i in range(5) %}
    LD.LUT {{i}} {{cr.lut}} LR15 ; INC LR15 1 ;;
{% endfor %}
channel:
    SET LR5 CR0 ;;
new_row:
    SET LR7 CR0 ;;
{% if resident %}
    LD.MULT.CYCLIC LR3 {{cr.in0}} LR0 ;;
    {% if ix == 2 %}
    {{number('LR13',128)}}
    SET LR12 LR3 ;;
    INC LR12 1 ;;
    LD.MULT.CYCLIC LR12 {{cr.in0}} LR13 ;;
    {% endif %}
    SET LR10 LR2 ; LD.MULT R0 LR2 {{cr.weights}} ;;
    {% for d in range(4) %}
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.ADD{{'.FIRST' if loop.first else ''}} ; INC LR10 1 {% if not loop.last %}; LD.MULT R0 LR10 {{cr.weights}}{% endif %} ;;
    {% endfor %}
resident_y:
    {% for x in range(out0_d3) %}
        {% set left = x*stride-padding %}
        {% for b in range(nb) %}
            {% set row = left//ip+b %}
            {% if 0 <= row < ix and [left,row*ip,0]|max < [left+kw,(row+1)*ip,in0_d3]|min %}
    SET LR10 LR2 ;;
    INC LR10 {{4+(x%phases)*wp+4*b}} ;;
    {{resident_dot('LR0' if row == 0 else 'LR13')}}
            {% endif %}
        {% endfor %}
    INC LR7 1 ;;
    {% endfor %}
    {{step('LR2',wy,'LR15')}}
    INC LR5 1 ;;
    BGE.S LR5 {{cr.output_dims}}.L activation ;;
    {{number('LR15',op*out0_d3)}}
    BLT.S LR7 LR15 resident_y ;;
{% else %}
new_y:
    SET LR6 CR0 ; SET LR8 CR0 ; SET LR14 CR0 ;;
    SET LR9 LR2 ; SET LR13 CR0 ;;
    INC LR9 4 ;;
{% if padding %}
    DEC LR8 {{(padding+ip-1)//ip}} ;;
    {% if (-padding)%ip %}INC LR14 {{(-padding)%ip}} ;;{% endif %}
{% endif %}
{% if iz > 1 %}
    SET LR15 LR5 ;;
    {% if stride == 2 %}ADD LR15 LR15 LR15 ;;{% endif %}
    {% if padding %}DEC LR15 {{padding}} ;;{% endif %}
vertical_chunk:
    DEC LR15 128 ; BLT.S LR15 {{cr.counts}}.H vertical_ready ;;
    INC LR13 1 ; B vertical_chunk ;;
vertical_ready:
    BLT.S LR13 {{cr.input_dims}}.H vertical_valid ;;
    DEC LR13 1 ;;
vertical_valid:
{% endif %}
    BNZ LR7 pixel ;;
initialize:
    SET LR10 LR2 ; LD.MULT R0 LR2 {{cr.weights}} ;;
{% for d in range(4) %}
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.ADD{{'.FIRST' if loop.first else ''}} ; INC LR10 1 {% if not loop.last %}; LD.MULT R0 LR10 {{cr.weights}}{% endif %} ;;
{% endfor %}
pixel:
    SET LR10 LR9 ; SET LR12 LR3 ;;
input_channel:
{% for b in range(nb) %}{{block(b)}}{% endfor %}
{% if cin > groups %}
    ADD LR12 LR12 {{cr.plane}} ; ADD LR15 LR3 {{cr.groupstep}} ;;
    BLT.S LR12 LR15 input_channel ;;
{% endif %}
    INC LR6 1 ; INC LR7 1 ;;
    BGE.S LR6 {{cr.output_dims}}.H next_y ;;
{% if ip == 1 %}
    INC LR8 {{stride}} ;;
{% else %}
    INC LR14 {{stride}} ;;
    {{number('LR15',ip)}}
    BLT.S LR14 LR15 phase ;;
    SUB LR14 LR14 LR15 ; INC LR8 1 ;;
phase:
{% endif %}
{% if phases > 1 %}
    {{number('LR15',(-padding)%ip)}}
    BEQ LR14 LR15 reset_phase ;;
    {{step('LR9',wp,'LR15')}}
    B phase_ready ;;
reset_phase:
    SET LR9 LR2 ;;
    INC LR9 4 ;;
phase_ready:
{% endif %}
    BLT.S LR7 {{cr.counts}}.H pixel ;;
    B activation ;;
next_y:
    {{step('LR2',wy,'LR15')}}
    INC LR5 1 ;;
    BGE.S LR5 {{cr.output_dims}}.L activation ;;
    {{number('LR15', [128,op*out0_d3]|min)}}
    BLT.S LR7 LR15 new_y ;;
{% endif %}
activation:
    {# Sub-bin averaging is the seed kernel's generic LUT store path. #}
    SET LR10 CR0 ; SET LR11 CR0 ; SET LR15 CR0 ; LD.MULT R0 LR0 {{cr.weights}} ;;
    INC LR15 {{samples-2}} ;;
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.MAX ; INC LR11 1 ; LD.MULT R0 LR11 {{cr.weights}} ;;
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.ADD ; INC LR11 1 ; LD.MULT R0 LR11 {{cr.weights}} ;;
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.ADD ; INC LR11 1 ; LD.MULT R0 LR11 {{cr.weights}}
        ; ACTIVATE.QUANTIZE generic {{ds}} {{oq}} {{cr.samples}} LR10 ;;
sample:
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.ADD ; INC LR10 1
        ; ACTIVATE.QUANTIZE generic {{ds}} {{oq}} {{cr.samples}} LR10 ; BLT.S LR10 LR15 sample ;;
    INC LR11 1 ; SET LR10 CR0 ; LD.MULT R0 LR11 {{cr.weights}} ;;
    LD.MULT.CYCLIC LR10 {{cr.samples}} LR0 ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ds}} {{oq}} ; ACC.ADD.FIRST ; INC LR10 1 ; LD.MULT.CYCLIC LR10 {{cr.samples}} LR0 ;;
sum:
    MULT.RC.VE LR0 LR0 0 LR0 {{ds}} {{oq}} ; ACC.ADD ; INC LR10 1 ; LD.MULT.CYCLIC LR10 {{cr.samples}} LR0 ; BLT.S LR10 LR15 sum ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ds}} {{oq}} ; ACC.ADD ;;
{% if out0_d3 > 128 %}
    BLT.S LR6 {{cr.output_dims}}.H full ;;
{% else %}
    BLT.S LR5 {{cr.output_dims}}.L full ;;
{% endif %}
    ACTIVATE.QUANTIZE identity {{cr.tail_ds}}.L {{oq}} {{cr.out0}} LR1 ; B stored ;;
full:
    ACTIVATE.QUANTIZE identity {{cr.tail_ds}}.H {{oq}} {{cr.out0}} LR1 ;;
stored:
    INC LR1 1 ;;
{% if out0_d3 > 128 %}
    SET LR7 CR0 ; BLT.S LR6 {{cr.output_dims}}.H initialize ;;
{% endif %}
    BLT.S LR5 {{cr.output_dims}}.L new_row ;;
    INC LR4 1 ;;
    BLT.S LR4 {{cr.counts}}.L channel ;;
    SET LR4 CR0 ; ADD LR3 LR3 {{cr.groupstep}} ;;
    {{number('LR15', ((in0_d3+ip-1)//ip)*iz*cin)}}
    BLT.S LR3 LR15 channel ;;
    HALT ;;
