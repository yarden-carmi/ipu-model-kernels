{% set ip = [1,128 // in0_d3]|max %}
{% set pitch = (in0_d3 + 127)//128 %}
{% set plane = ((in0_d2+ip-1)//ip)*pitch %}
{% set ni = cin//groups %}
{% set no = cout//groups %}
{% set q = cr.qf_in0 ~ '.L' %}
{% set full = cr.ds_dot ~ '.H' %}
{% set one = cr.ds_dot ~ '.L' %}
{% set oq = cr.qf_out0 ~ '.L' %}
{% set ns = 16 %}
{% set dense = groups == 1 and cout <= 128 and 65 <= w <= 256 %}
{% macro shift(r,n) %}
{% for a in range(0,n|abs,255) %}
    {{ 'INC' if n>0 else 'DEC' }} {{r}} {{[255,(n|abs)-a]|min}} ;;
{% endfor %}
{% endmacro %}
{% macro store(ds, tag) %}
    SET LR15 CR0 ; SET LR13 CR1 ; SET LR11 CR0 ;;
    LD.MULT R1 LR13 {{cr.weights}} ;;
    INC LR15 128 ; INC LR13 1 ; LD.MULT R0 LR13 {{cr.weights}} ;;
    MULT.EE LR15 CR1 0 LR0 {{full}} {{q}} ; ACC.MAX ; INC LR13 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{full}} {{q}} ; ACC.ADD ; LD.MULT R0 LR13 {{cr.weights}} ; SET LR14 CR0 ;;
    INC LR13 1 ; MULT.VE LR0 CR1 0 LR0 {{full}} {{q}} ; ACC.ADD ; LD.MULT R0 LR13 {{cr.weights}} ; ACTIVATE.QUANTIZE generic {{ds}} {{oq}} {{cr.samples}} LR11 ;;
    {{shift('LR14',ns-2)}}
sample_{{tag}}:
    MULT.VE LR0 CR1 0 LR0 {{full}} {{q}} ; ACC.ADD ; INC LR11 1 ; ACTIVATE.QUANTIZE generic {{ds}} {{oq}} {{cr.samples}} LR11 ; BLT.S LR11 LR14 sample_{{tag}} ;;
    INC LR13 1 ; LD.MULT R0 LR13 {{cr.weights}} ; SET LR11 CR0 ;;
    LD.MULT.CYCLIC LR11 {{cr.samples}} LR0 ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{full}} {{oq}} ; ACC.ADD.FIRST ; INC LR11 1 ; LD.MULT.CYCLIC LR11 {{cr.samples}} LR0 ;;
sum_{{tag}}:
    MULT.RC.VE LR0 LR0 0 LR0 {{full}} {{oq}} ; ACC.ADD ; INC LR11 1 ; LD.MULT.CYCLIC LR11 {{cr.samples}} LR0 ; BLT.S LR11 LR14 sum_{{tag}} ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{full}} {{oq}} ; ACC.ADD ; ACTIVATE.QUANTIZE identity {{ds}} {{oq}} {{cr.out0}} LR1 ; INC LR1 1 ;;
{% endmacro %}
{% macro dot(src, x, dx=0) %}
    MULT.RC.VE LR13 {{src}} 0 LR0 {{one}} {{q}} ; AGG.SUM LR4 {{one}}{% if x %} ; INC LR13 {{x}}{% endif %}{% if dx %} ; {{'INC' if dx > 0 else 'DEC'}} {{src}} {{dx|abs}}{% endif %} ;;
    MULT.RC.VE LR13 {{src}} 0 LR0 {{one}} {{q}} ; AGG.SUM LR4 {{one}} ; INC LR13 128 ;;
    MULT.RC.VE LR13 {{src}} 0 LR0 {{one}} {{q}} ; AGG.SUM LR4 {{one}} ; INC LR13 128 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR5 CR0 ;;
    SET LR6 CR1 ; SET LR15 CR0 ; DEC LR1 1 ;;
    DEC LR15 1 ;;
{% for i in range(5) %}
    LD.LUT {{i}} {{cr.lut}} LR15 ; INC LR15 1 ;;
{% endfor %}
    SET LR2 CR0 ; SET LR3 CR0 ;;
{% if dense %}
    SET LR5 CR0 ;;
    {{shift('LR5',-padding*pitch)}}
dense_pixel:
    SET LR8 CR0 ; SET LR9 CR0 ; SET LR7 LR5 ;;
    INC LR8 6 ; LD.MULT.CYCLIC LR8 {{cr.weights}} LR0 ;;
{% for d in range(3) %}
    MULT.RC.VE LR0 CR1 0 LR0 {{full}} {{q}} ; ACC.ADD{{'.FIRST' if loop.first else ''}} ; INC LR8 1 ; LD.MULT.CYCLIC LR8 {{cr.weights}} LR0 ;;
{% endfor %}
dense_channel:
    SET LR10 CR0 ; SET LR11 LR7 ; SET LR6 LR2 ;;
    {{shift('LR6',-padding)}}
dense_y:
    {% if padding %}BLT.S LR6 CR0 dense_skip_y ;;{% endif %}
    {% if padding %}BGE.S LR6 {{cr.hw}}.L dense_skip_y ;;{% endif %}
    LD.MULT R0 LR11 {{cr.in0}} ; SET LR12 LR3 ;;
    {% if pitch == 2 %}INC LR11 1 ; LD.MULT R1 LR11 {{cr.in0}} ;;{% endif %}
    {{shift('LR12',-padding)}}
{% for x in range(kw) %}
{% if x %}INC LR12 1 ;;{% endif %}
{% set guard = x < padding or (out0_d3-1)*stride+x-padding >= w %}
{% if x < padding %}BLT.S LR12 CR0 dense_skip_x{{x}} ;;{% endif %}
{% if (out0_d3-1)*stride+x-padding >= w %}BGE.S LR12 {{cr.hw}}.H dense_skip_x{{x}} ;;{% endif %}
{% for d in range(3) %}
    MULT.RC.VE LR0 LR12 0 LR0 {{full}} {{q}} ; ACC.ADD ; INC LR8 1 ; LD.MULT.CYCLIC LR8 {{cr.weights}} LR0 ;;
{% endfor %}
{% if guard %}
    B dense_done_x{{x}} ;;
dense_skip_x{{x}}:
    INC LR8 3 ; LD.MULT.CYCLIC LR8 {{cr.weights}} LR0 ;;
dense_done_x{{x}}:
{% endif %}
{% endfor %}
{% if padding %}
    B dense_done_y ;;
dense_skip_y:
    INC LR8 {{3*kw}} ; LD.MULT.CYCLIC LR8 {{cr.weights}} LR0{% if pitch == 2 %} ; INC LR11 1{% endif %} ;;
dense_done_y:
{% endif %}
    INC LR11 1 ; INC LR10 1 ; INC LR6 1 ;;
    SET LR15 CR0 ;;
    INC LR15 {{kh}} ;;
    BLT.S LR10 LR15 dense_y ;;
    INC LR9 1 ; ADD LR7 LR7 {{cr.plane}} ; SET LR15 CR0 ;;
    {{shift('LR15',cin)}}
    BLT.S LR9 LR15 dense_channel ;;
    {{store(cr.ds_row ~ '.H','dense')}}
    INC LR3 {{stride}} ;;
    BLT.S LR3 {{cr.xb}} dense_pixel ;;
    SET LR3 CR0 ; INC LR2 {{stride}} ; INC LR5 {{stride*pitch}} ;;
    BLT.S LR2 {{cr.yb}} dense_pixel ;;
    HALT ;;
{% else %}
pixel:
    SET LR6 CR0 ; SET LR5 CR0 ;;
    INC LR6 6 ;;
channel_tile:
    LD.MULT R0 LR0 {{cr.weights}} ; SET LR4 CR0 ;;
    MULT.VE LR0 CR1 0 LR0 {{full}} {{q}} ; ACC.ADD.FIRST ;;
channel:
    SET LR8 LR6 ;;
{% for d in range(3) %}
    LD.MULT R0 LR8 {{cr.weights}} ;;
    MULT.EE LR0 CR1 0 LR0 {{one}} {{q}} ; AGG.SUM LR4 {{one}} ; INC LR8 1 ;;
{% endfor %}
    SET LR7 LR5 ; SET LR8 LR6 ;;
input_channel:
    SET LR13 CR0 ; SET LR9 LR2 ; SET LR10 CR0 ;;
    {% if padding %}DEC LR9 {{padding}} ;{% endif %} INC LR10 14 ; LD.MULT.CYCLIC LR8 {{cr.weights}} LR13 ;;
    INC LR13 128 ; INC LR8 1 ; LD.MULT.CYCLIC LR8 {{cr.weights}} LR13 ;;
    INC LR13 128 ; INC LR8 1 ; LD.MULT.CYCLIC LR8 {{cr.weights}} LR13 ;;
    INC LR8 1{% if in0_d3 == 14 and in0_d2 <= 18 and ni == 1 and pitch == 1 %} ; SET LR15 LR2{% endif %} ;;
    {% if in0_d3 == 14 and in0_d2 <= 18 and ni == 1 and pitch == 1 %}{{shift('LR15',kh-padding-1)}}{% endif %}
kernel_y:
    {% if padding %}BLT.S LR9 CR0 next_y ;;{% endif %}
    BGE.S LR9 {{cr.hw}}.L next_y ;;
    SET LR11 LR7 ; SET LR12 LR9{% if in0_d3 == 14 and in0_d2 <= 18 %} ; SET LR14 CR0{% endif %} ;;
{% if ip > 1 %}
{% if in0_d3 == 14 and in0_d2 <= 18 %}
    INC LR14 9 ;; BLT.S LR12 LR14 slot_found ;;
    SUB LR12 LR12 LR14 ; INC LR11 1 ;;
slot_found:
    ADD LR12 LR12 LR12 ;;
    SET LR14 LR12 ; ADD LR12 LR12 LR12 ;;
    ADD LR12 LR12 LR12 ;;
    ADD LR12 LR12 LR12 ;;
    SUB LR12 LR12 LR14 ;;
{% else %}
    SET LR14 CR0 ;; {{shift('LR14',ip)}}
    BLT.S LR12 LR14 slot_found ;;
input_slot:
    SUB LR12 LR12 LR14 ; INC LR11 1 ;;
    BGE.S LR12 LR14 input_slot ;;
slot_found:
    SET LR14 LR12 ; SET LR12 CR0 ;;
{% for bit in range(8) %}
    {% if (in0_d3 // (2**bit)) % 2 %}ADD LR12 LR12 LR14 ;;{% endif %}
    {% if 2**(bit+1) <= in0_d3 %}ADD LR14 LR14 LR14 ;;{% endif %}
{% endfor %}
{% endif %}
{% else %}
{% for bit in range(6) %}
    {% if (pitch // (2**bit)) % 2 %}ADD LR11 LR11 LR12 ;;{% endif %}
    {% if 2**(bit+1) <= pitch %}ADD LR12 LR12 LR12 ;;{% endif %}
{% endfor %}
    SET LR12 CR0 ;;
{% endif %}
{% if pitch <= 2 %}
    LD.MULT R0 LR11 {{cr.in0}} ; ADD LR12 LR12 LR3 ;;
    {% if pitch == 2 %}INC LR11 1 ; LD.MULT R1 LR11 {{cr.in0}} ;;{% endif %}
{% endif %}
{% for x in range(kw) %}
    {% set dx = x-padding %}
    {% set skip = 'next_y' if loop.last else 'skip_x' ~ x %}
    {% set guard = dx < 0 or (out0_d3-1)*stride+dx >= w %}
    {% set coord = 'LR11' if pitch <= 2 else 'LR14' %}
    SET LR13 LR10{% if guard or pitch > 2 %} ; SET {{coord}} LR3{% endif %}{% if in0_d3 == 14 and in0_d2 <= 18 and x %} ; INC LR12 1{% elif in0_d3 == 14 and in0_d2 <= 18 and padding %} ; DEC LR12 {{padding}}{% elif pitch <= 2 and dx and not (in0_d3 == 14 and in0_d2 <= 18) %} ; SET LR14 LR12{% endif %} ;;
    {% if guard or pitch > 2 %}{{shift(coord,dx)}}{% endif %}
    {% if dx < 0 %}BLT.S {{coord}} CR0 {{skip}} ;;{% endif %}
    {% if (out0_d3-1)*stride+dx >= w %}BGE.S {{coord}} {{cr.hw}}.H {{skip}} ;;{% endif %}
    {% if pitch > 2 %}
    SET LR15 CR0 ; SET LR12 LR11 ;;
    INC LR15 128 ;;
    BLT.S LR14 LR15 chunk_found{{x}} ;;
chunk_x{{x}}:
    DEC LR14 128 ; INC LR12 1 ;;
    BGE.S LR14 LR15 chunk_x{{x}} ;;
chunk_found{{x}}:
    LD.MULT R0 LR12 {{cr.in0}} ; SET LR12 LR14 ;;
    {% endif %}
    {{dot('LR12' if in0_d3 == 14 and in0_d2 <= 18 else ('LR14' if pitch <= 2 and dx else 'LR12'), x, 0 if in0_d3 == 14 and in0_d2 <= 18 else (dx if pitch <= 2 else 0))}}
{% if not loop.last %}{{skip}}:{% endif %}
{% endfor %}
next_y:
{% if in0_d3 == 14 and in0_d2 <= 18 and ni == 1 and pitch == 1 %}
    INC LR9 1 ; INC LR10 16 ; BLT.S LR9 LR15 kernel_y ;;
{% else %}
    SET LR14 LR2 ; INC LR9 1 ; INC LR10 16 ;;
    {{shift('LR14',kh-padding)}}
    BLT.S LR9 LR14 kernel_y ;;
{% endif %}
{% if ni > 1 %}
    SET LR14 LR6 ; ADD LR7 LR7 {{cr.plane}} ;;
    {{shift('LR14',3*ni)}}
    BLT.S LR8 LR14 input_channel ;;
{% endif %}
    SET LR6 LR8 ; INC LR4 1 ;;
    BGE.S LR6 {{cr.weight_end}} store_tail ;;
{% if groups > 1 %}
    {% if no != 1 %}
    SET LR15 LR6 ; SET LR14 CR0 ;;
    DEC LR15 6 ;;
    {{shift('LR14',3*ni*no)}}
group_remainder:
    SUB LR15 LR15 LR14 ;;
    BGE.S LR15 LR14 group_remainder ;;
    BNE LR15 CR0 channel_next ;;
    {% endif %}
    {% if ni == 1 %}ADD LR5 LR5 {{cr.plane}} ;;{% else %}{{shift('LR5',plane*ni)}}{% endif %}
{% endif %}
channel_next:
    SET LR15 CR0 ;; INC LR15 128 ;;
    BLT.S LR4 LR15 channel ;;
    {{store(cr.ds_row ~ '.L','full')}}
    B channel_tile ;;
store_tail:
    {{store(cr.ds_row ~ '.H','tail')}}
    INC LR3 {{stride}} ;;
    BLT.S LR3 {{cr.xb}} pixel ;;
    SET LR3 CR0 ; INC LR2 {{stride}} ;;
    BLT.S LR2 {{cr.yb}} pixel ;;
done:
    HALT ;;
{% endif %}
