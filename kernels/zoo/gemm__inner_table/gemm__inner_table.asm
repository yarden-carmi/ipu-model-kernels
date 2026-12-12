{% set iq = cr.qf_in0 ~ '.L' %}
{% set oq = cr.qf_out0 ~ '.L' %}
{% set ds = cr.body ~ '.L' %}
{% set chunks = (k + 127) // 128 %}
{% macro v(op, extra='', q=iq) %}
 MULT.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.{{op}} {{extra}} ;;
{% endmacro %}
{% macro activation() %}
 SET LR11 CR0 ; SET LR12 CR0 ; SET LR13 CR0 ;;
 LD.MULT R0 LR11 {{cr.neg}} ;;
 INC LR13 32 ; ACTIVATE.QUANTIZE identity {{ds}} {{iq}} {{cr.tmp}} LR13 ;;
 {{v('MAX', '; INC LR11 1 ; LD.MULT R0 LR11 ' ~ cr.neg)}}
 {{v('ADD', '; INC LR11 5 ; LD.MULT R0 LR11 ' ~ cr.neg)}}
 {{v('ADD', '; DEC LR11 4 ; LD.MULT R0 LR11 ' ~ cr.neg ~ ' ; ACTIVATE.QUANTIZE generic ' ~ ds ~ ' ' ~ iq ~ ' ' ~ cr.tmp ~ ' LR12')}}
 SET LR7 CR0 ;; INC LR7 30 ;;
sample:
 {{v('ADD', '; INC LR12 1 ; ACTIVATE.QUANTIZE generic ' ~ ds ~ ' ' ~ iq ~ ' ' ~ cr.tmp ~ ' LR12 ; BLT.S LR12 LR7 sample')}}
 INC LR11 1 ; SET LR12 CR0 ; LD.MULT R0 LR11 {{cr.neg}} ;;
 LD.MULT.CYCLIC LR12 {{cr.tmp}} LR0 ;;
 INC LR13 1 ; MULT.VE LR0 CR1 0 LR0 {{ds}} {{iq}} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ds}} {{iq}} {{cr.tmp}} LR13 ;;
 LD.MULT R0 LR13 {{cr.tmp}} ;;
 MULT.RC.VE LR0 LR0 0 LR0 {{ds}} {{iq}} ; ACC.ADD.FIRST ; INC LR12 1 ; LD.MULT.CYCLIC LR12 {{cr.tmp}} LR0 ;;
sum:
 MULT.RC.VE LR0 LR0 0 LR0 {{ds}} {{iq}} ; ACC.ADD ; INC LR12 1 ; LD.MULT.CYCLIC LR12 {{cr.tmp}} LR0 ; BLT.S LR12 LR7 sum ;;
 MULT.RC.VE LR0 LR0 0 LR0 {{ds}} {{iq}} ; ACC.ADD ;;
 DEC LR13 1 ; LD.MULT.CYCLIC LR13 {{cr.tmp}} LR0 ;;
 INC LR13 1 ; ACTIVATE.QUANTIZE identity {{ds}} {{iq}} {{cr.tmp}} LR13 ;;
 INC LR11 7 ; LD.MULT R0 LR11 {{cr.neg}} ;;
 MULT.RC.VE LR0 LR0 0 LR0 {{ds}} {{iq}} ; ACC.SUB.FIRST ;;
 MULT.RC.VE LR0 LR0 0 LR0 {{ds}} {{iq}} ; ACC.MAX ; INC LR11 1 ; LD.MULT R0 LR11 {{cr.neg}} ;;
 {{v('SUB', '; INC LR13 1 ; ACTIVATE.QUANTIZE relu6 ' ~ ds ~ ' ' ~ iq ~ ' ' ~ cr.tmp ~ ' LR13')}}
 LD.MULT R0 LR13 {{cr.tmp}} ;;
 {{v('SUB.FIRST', '; INC LR11 1 ; LD.MULT R0 LR11 ' ~ cr.neg)}}
 {{v('ADD', '; ACTIVATE.QUANTIZE relu ' ~ ds ~ ' ' ~ iq ~ ' ' ~ cr.tmp ~ ' LR13 ; DEC LR11 4')}}
 LD.MULT R0 LR11 {{cr.neg}} ;;
 MULT.RC.VE LR0 LR0 0 LR0 {{ds}} {{iq}} ; ACC.ADD.FIRST ; INC LR11 5 ; LD.MULT R0 LR11 {{cr.neg}} ;;
 {{v('ADD', '; INC LR13 1 ; ACTIVATE.QUANTIZE identity ' ~ ds ~ ' ' ~ iq ~ ' ' ~ cr.tmp ~ ' LR13')}}
 LD.MULT R0 LR13 {{cr.tmp}} ;;
 MULT.RC.VV LR0 R0 0 LR0 {{ds}} {{iq}} ; ACC.ADD.FIRST ; DEC LR13 2 ; LD.MULT R0 LR13 {{cr.tmp}} ;;
 {{v('SUB', '; INC LR13 2 ; ACTIVATE.QUANTIZE identity ' ~ ds ~ ' ' ~ iq ~ ' ' ~ cr.tmp ~ ' LR13', iq)}}
 LD.MULT R0 LR13 {{cr.tmp}} ;;
 DEC LR13 1 ; LD.MULT.CYCLIC LR13 {{cr.tmp}} LR0 ;;
 MULT.RC.VV LR0 R0 0 LR0 {{ds}} {{iq}} ; ACC.ADD.FIRST ; DEC LR13 1 ; LD.MULT R0 LR13 {{cr.tmp}} ;;
 {{v('ADD', '', iq)}}
{% endmacro %}
{% macro number(r, n) %}
 SET {{r}} CR0 ;;
 {% for bit in range(n.bit_length()-1, -1, -1) %}
 {% if not loop.first %}ADD {{r}} {{r}} {{r}} ;;{% endif %}
 {% if (n // 2**bit) % 2 %}INC {{r}} 1 ;;{% endif %}
 {% endfor %}
{% endmacro %}
 SET LR0 CR0 ;;
 DEC LR0 1 ;;
 {% for i in range(5) %}
 LD.LUT {{i}} {{cr.lut}} LR0 ; INC LR0 1 ;;
 {% endfor %}
 SET LR0 CR0 ; SET LR3 CR0 ; SET LR14 CR0 ;;
 DEC LR3 1 ;;
batch:
 SET LR2 CR0 ; SET LR4 CR0 ;;
channel:
 SET LR9 LR14 ; SET LR10 CR0 ;;
tile:
 SET LR11 CR0 ; SET LR1 LR9 ;;
 DEC LR1 1 ;;
row:
 SET LR5 LR2 ;;
 DEC LR5 1 ;;
 LD.MULT.CYCLIC LR5 {{cr.w}} LR0 ; INC LR5 1 ;;
 MULT.RC.VE LR0 CR1 0 LR0 {{ds}} {{iq}} ; AGG.SUM.FIRST LR11 {{ds}} ; LD.MULT.CYCLIC LR5 {{cr.w}} LR0 ; INC LR5 1 ;;
 MULT.RC.VE LR0 CR1 0 LR0 {{ds}} {{iq}} ; AGG.SUM LR11 {{ds}} ; LD.MULT.CYCLIC LR5 {{cr.w}} LR0 ; INC LR5 1 ;;
 MULT.RC.VE LR0 CR1 0 LR0 {{ds}} {{iq}} ; AGG.SUM LR11 {{ds}} ; LD.MULT R0 LR1 {{cr.in0}} ; INC LR1 1 ;;
 {% if chunks <= 32 %}
 {% for chunk in range(chunks) %}
 LD.MULT.CYCLIC LR5 {{cr.w}} LR0 ; INC LR5 1 ;;
 MULT.RC.VV LR0 R0 0 LR0 {{ds}} {{iq}} ; AGG.SUM LR11 {{ds}} ; LD.MULT.CYCLIC LR5 {{cr.w}} LR0 ; INC LR5 1 ;;
 MULT.RC.VV LR0 R0 0 LR0 {{ds}} {{iq}} ; AGG.SUM LR11 {{ds}} ; LD.MULT.CYCLIC LR5 {{cr.w}} LR0 ; INC LR5 1 ;;
 MULT.RC.VV LR0 R0 0 LR0 {{ds}} {{iq}} ; AGG.SUM LR11 {{ds}} {% if not loop.last %}; LD.MULT R0 LR1 {{cr.in0}} ; INC LR1 1{% endif %} ;;
 {% endfor %}
 {% else %}
 {{number('LR6', chunks)}}
chunk:
 LD.MULT.CYCLIC LR5 {{cr.w}} LR0 ; INC LR5 1 ;;
 MULT.RC.VV LR0 R0 0 LR0 {{ds}} {{iq}} ; AGG.SUM LR11 {{ds}} ; LD.MULT.CYCLIC LR5 {{cr.w}} LR0 ; INC LR5 1 ;;
 MULT.RC.VV LR0 R0 0 LR0 {{ds}} {{iq}} ; AGG.SUM LR11 {{ds}} ; LD.MULT.CYCLIC LR5 {{cr.w}} LR0 ; INC LR5 1 ;;
 MULT.RC.VV LR0 R0 0 LR0 {{ds}} {{iq}} ; AGG.SUM LR11 {{ds}} ; DEC LR6 1 ; BEQ LR6 CR1 end_chunk ;;
 LD.MULT R0 LR1 {{cr.in0}} ; INC LR1 1 ; B chunk ;;
end_chunk:
 {% endif %}
 INC LR11 1 ; INC LR10 1 ;;
 {{number('LR15', in0_d1)}}
 BEQ LR10 LR15 store ;;
 {{number('LR15', 128)}}
 BLT.S LR11 LR15 row ;;
store:
 INC LR1 1 ;;
 SET LR9 LR1 ;;
 {{activation()}}
 {% if in0_d1 % 128 %}
 {{number('LR15', in0_d1)}}
 BEQ LR10 LR15 store_tail ;;
 {% endif %}
 ACTIVATE.QUANTIZE identity {{ds}} {{oq}} {{cr.out0}} LR3 ; INC LR3 1 ;;
 B next_tile ;;
 {% if in0_d1 % 128 %}
store_tail:
 ACTIVATE.QUANTIZE identity {{cr.tail}}.L {{oq}} {{cr.out0}} LR3 ; INC LR3 1 ;;
 {% endif %}
next_tile:
 {{number('LR15', in0_d1)}}
 BLT.S LR10 LR15 tile ;;
 {{number('LR15', 3 + 3 * chunks)}}
 ADD LR2 LR2 LR15 ; INC LR4 1 ;;
 {{number('LR15', n)}}
 BLT.S LR4 LR15 channel ;;
 {{number('LR15', in0_d1 * chunks)}}
 ADD LR14 LR14 LR15 ;;
 BLT.S LR14 {{cr.input_rows}} batch ;;
 HALT ;;
