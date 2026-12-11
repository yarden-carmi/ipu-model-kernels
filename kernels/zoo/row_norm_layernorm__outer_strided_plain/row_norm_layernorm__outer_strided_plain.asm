{% set q = cr.qf_gamma ~ '.L' %}
{% set iq = cr.qf_in0 ~ '.L' %}
{% set full = cr.tail ~ '.H' %}
{% set tail = cr.tail ~ '.L' %}
{% set slots = ['LR0','LR3'] %}
{% set k = (channels + 127) // 128 %}
{% set exact_recip = channels == 2**(channels.bit_length()-1) %}
{% set direct_mean = k == 1 and exact_recip %}
{% set step = 'LR13' %}
{% set stage = 32 + 2*k %}
{% set period3 = k == 2 and channels >= 132 and rows % channels != 0 and (3*rows) % channels == 0 and (3*rows // channels)*k <= 127 %}
{% macro inputptr() %}{% for i in range(3) %}ADD LR5 LR5 {{cr.M}} ;;{% endfor %} INC LR5 {{stage}} ;;{% endmacro %}
{% macro number(r,n) %}
 SET {{r}} CR0 ;;
 {% for bit in range(n.bit_length()-1,-1,-1) %}
 {% if not loop.first %}ADD {{r}} {{r}} {{r}} ;;{% endif %}
 {% if (n // 2**bit) % 2 %}INC {{r}} 1 ;;{% endif %}
 {% endfor %}
{% endmacro %}
{% macro scalar(op='ADD',imm='CR1',fmt=q) %}
 MULT.VE LR0 {{ imm }} 0 LR0 {{ full }} {{ fmt }} ; ACC.{{ op }}
{% endmacro %}
{% macro mac(slot,op='ADD',src='R0') %}
 MULT.RC.VV {{ slot }} {{ src }} 0 LR0 {{ full }} {{ q }} ; ACC.{{ op }}
{% endmacro %}
{% macro product(a,na,b,nb,dest) %}
 SET LR1 {{ a }} ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR0 ; SET LR4 {{ b }} ; SET LR8 {{ dest }} ;;
 LD.MULT R0 LR4 {{ cr.tmp }} ;;
 {% for i in range(na) %}{% for j in range(nb) %}
 MULT.RC.VV LR0 R{{ j }} 0 LR0 {{ full }} {{ q }} ; ACC.ADD{% if i == 0 and j == 0 %}.FIRST{% endif %}{% if nb == 2 and i == 0 and j == 0 %} ; INC LR4 1 ; LD.MULT R1 LR4 {{ cr.tmp }}{% endif %}{% if loop.last and i + 1 < na %} ; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR0{% endif %}{% if loop.last and i + 1 == na %} ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR8{% endif %} ;;
 {% endfor %}{% endfor %}
 LD.MULT R0 LR8 {{ cr.tmp }} ;;
 {{ scalar('SUB') }} ; INC LR8 1 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR8 ;;
{% endmacro %}
{% macro newton(n) %}
 {{ product('LR5',n,'LR5',n,'LR7') }}
 {{ product('LR6',3,'LR7',2,'LR9') }}
 {{ product('LR5',n,'LR9',2,'LR10') }}
 SET LR1 LR5 ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR0 ;;
 {% for i in range(n) %}
 MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD{% if loop.first %}.FIRST{% endif %} ;;
 MULT.RC.VE LR0 {{ cr.half }} 0 LR0 {{ full }} {{ q }} ; ACC.ADD{% if not loop.last %} ; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR0{% else %} ; SET LR1 LR10 ; LD.MULT R0 LR1 {{ cr.tmp }}{% endif %} ;;
 {% endfor %}
 MULT.VE LR0 {{ cr.half }} 0 LR0 {{ full }} {{ q }} ; ACC.SUB ; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.tmp }} ;;
 MULT.VE LR0 {{ cr.half }} 0 LR0 {{ full }} {{ q }} ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR5 ;;
 LD.MULT R0 LR5 {{ cr.tmp }} ; SET LR1 LR5 ;;
 {{ scalar('SUB') }} ; INC LR1 1 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR1 ;;
{% endmacro %}
{% macro encode(reg,pieces,ds=full) %}
 ACTIVATE.QUANTIZE identity {{ ds }} {{ q }} {{ cr.tmp }} {{ reg }} ;;
 {% for i in range(pieces-1) %}
 LD.MULT R0 {{ reg }} {{ cr.tmp }} ;;
 {{ scalar('SUB') }} ; INC {{ reg }} 1 ; ACTIVATE.QUANTIZE identity {{ ds }} {{ q }} {{ cr.tmp }} {{ reg }} ;;
  {% endfor %}
{% endmacro %}
{% macro average(staged=false) %}
 {% if not staged %}{{ encode('LR0',1) }}{% endif %}
 LD.MULT R0 LR0 {{ cr.tmp }} ; SET LR1 CR0 ;;
 {{ scalar('SUB') }} ; INC LR1 1 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR1 ;;
 LD.MULT R0 LR1 {{ cr.tmp }} ;;
 {{ scalar('SUB') }} ; INC LR1 1 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR1 ;;
 {# For power-of-two widths only the first folded reciprocal piece is nonzero. #}
 {% for i in range(1 if exact_recip else 3) %}
 {% if i %}SET LR1 CR0 ;; INC LR1 {{ i }} ; LD.MULT.CYCLIC LR1 {{ cr.crow }} LR0 ;;
 {% else %}LD.MULT.CYCLIC LR0 {{ cr.crow }} LR0 ;;{% endif %}
 SET LR1 CR0 ; LD.MULT R0 LR1 {{ cr.tmp }} ;;
 {% for j in range(3) %}
 MULT.RC.VE LR0 LR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD{% if i == 0 and j == 0 %}.FIRST{% endif %}{% if not loop.last %} ; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.tmp }}{% endif %} ;;
 {% endfor %}
 {% endfor %}
{% endmacro %}
{% macro sum_chunk(ds,first=false,advance=false) %}
 LD.MULT R0 LR5 {{ cr.tmp }}{% if advance %} ; INC LR5 1{% endif %} ;;
 MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; AGG.SUM{% if first %}.FIRST{% endif %} LR0 {{ ds }}
{% endmacro %}
{% macro center(ds,advance) %}
 {% if k == 1 %}
 MULT.RC.VE LR4 CR1 0 LR0 {{ full }} {{ iq }} ; ACC.ADD.FIRST ; SET LR1 LR8 ; LD.MULT R0 LR8 {{ cr.tmp }} ;;
 {% else %}
 LD.MULT R0 LR5 {{ cr.in0 }} ; SET LR1 LR8 ;;
 {{ scalar('ADD.FIRST',fmt=iq) }} ; LD.MULT R0 LR1 {{ cr.tmp }}{% if advance %} ; INC LR5 1{% endif %} ;;
 {% endif %}
 {% for i in range(3) %}
 {% if direct_mean %}MULT.EE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.SUB{% else %}{{ scalar('SUB') }}{% endif %}{% if not loop.last %} ; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.tmp }}{% else %} ; ACTIVATE.QUANTIZE identity {{ ds }} {{ q }} {{ cr.tmp }} LR9{% endif %} ;;
 {% endfor %}
 LD.MULT R0 LR9 {{ cr.tmp }} ;;
 {{ scalar('SUB') }} ; INC LR9 1 ; ACTIVATE.QUANTIZE identity {{ ds }} {{ q }} {{ cr.tmp }} LR9 ;;
{% endmacro %}
{% macro center_cached(ds,advance,src) %}
 MULT.RC.VE {{ src }} CR1 0 LR0 {{ full }} {{ iq }} ; ACC.ADD.FIRST{% if src == 'LR15' %} ; INC LR9 1 ; SET LR1 LR8{% else %} ; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR3{% endif %} ;;
 {% if src == 'LR15' %}INC LR1 1 ;;{% endif %}
 {% for slot in slots %}
  MULT.RC.VE {{ slot }} CR1 0 LR0 {{ full }} {{ q }} ; ACC.SUB{% if loop.last %} ; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.tmp }}{% endif %} ;;
 {% endfor %}
 {{ scalar('SUB') }} ; ACTIVATE.QUANTIZE identity {{ ds }} {{ q }} {{ cr.tmp }} LR9 ;;
 LD.MULT R0 LR9 {{ cr.tmp }} ;;
 {{ scalar('SUB') }} ; INC LR9 1 ; ACTIVATE.QUANTIZE identity {{ ds }} {{ q }} {{ cr.tmp }} LR9 ;;
{% endmacro %}
{% macro variance(first=false,next=false) %}
 LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR0 ;;
 MULT.RC.VS LR0 0 LR0 {{ full }} {{ q }} ; AGG.SUM{% if first %}.FIRST{% endif %} LR0 {{ full }} ; INC LR9 1 ; LD.MULT R0 LR9 {{ cr.tmp }} ;;
 {% for i in range(2) %}
 MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ q }} ; AGG.SUM LR0 {{ full }}{% if loop.first %} ; LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR3{% endif %} ;;
 {% endfor %}
 MULT.RC.VS LR3 0 LR0 {{ full }} {{ q }} ; AGG.SUM LR0 {{ full }} ; INC LR9 1
{% endmacro %}
{% macro input_store(ds) %}
 ACTIVATE.QUANTIZE identity {{ds}} {{iq}} {{cr.tmp}} LR8 ; ADD LR13 LR8 {{cr.M}} ;;
 LD.MULT R0 LR8 {{cr.tmp}} ;;
 {{scalar('SUB',fmt=iq)}} ; ACTIVATE.QUANTIZE identity {{ds}} {{iq}} {{cr.tmp}} LR13 ;;
{% endmacro %}
{# Three channels advance by a whole number of physical row groups.
   Decode each stream once per chunk, then pipeline the three loads. #}
{% macro gather_three(tag, width, ds, next_chunk=false) %}
 {% set ptrs = ['LR1', 'LR2', 'LR7'] %}
 {% set lanes = ['LR13', 'LR6', 'LR15'] %}
 {% for i in range(3) %}
 SET {{ ptrs[i] }} LR3 ; SET {{ lanes[i] }} LR4 ; BLT.S LR4 LR11 {{ tag }}_lane{{ i }} ;;
 INC {{ ptrs[i] }} 1 ; DEC {{ lanes[i] }} 128 ;;
 {{ tag }}_lane{{ i }}:
 {% if not loop.last %}
 INC LR4 {{ rows % channels }}{% if rows // channels %} ; INC LR3 {{ (rows // channels)*k }}{% endif %} ;;
 BLT.S LR4 LR10 {{ tag }}_phase{{ i }} ;;
 SUB LR4 LR4 LR10 ; INC LR3 {{ k }} ;;
 {{ tag }}_phase{{ i }}:
 {% endif %}
 {% endfor %}
 {# The branch sees the lane counter before the final increment. #}
 {{ number('LR14', width // 3 * 3 - 2) }}
 SET LR5 CR0 ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
 DEC LR5 1 ;;
 {{ tag }}_triplet:
 {% for i in range(3) %}
 MULT.EE {{ lanes[i] }} CR1 0 LR0 {{ full }} {{ iq }} ; AGG.SUM.FIRST LR5 {{ cr.outtail }}.H ; INC LR5 1 ; INC {{ ptrs[i] }} {{ (3*rows // channels)*k }} ; LD.MULT R0 {{ ptrs[(i+1)%3] }} {{ cr.in0 }}{% if loop.last %} ; BLT.S LR5 LR14 {{ tag }}_triplet{% endif %} ;;
 {% endfor %}
 {% for i in range(width % 3) %}
 MULT.EE {{ lanes[i] }} CR1 0 LR0 {{ full }} {{ iq }} ; AGG.SUM.FIRST LR5 {{ cr.outtail }}.H ; INC LR5 1{% if not loop.last %} ; LD.MULT R0 {{ ptrs[i+1] }} {{ cr.in0 }}{% endif %} ;;
 {% endfor %}
 {{ input_store(ds) }}
 INC LR8 1 ;;
 {% if next_chunk %}
 {# LR3:LR4 still describe the third channel of this chunk. #}
 {{ number('LR14', ((width-2)*rows // channels)*k) }}
 ADD LR3 LR3 LR14{% if ((width-2)*rows) % channels %} ; INC LR4 {{ ((width-2)*rows) % channels }}{% endif %} ;;
 {% if ((width-2)*rows) % channels %}
 BLT.S LR4 LR10 {{ tag }}_advance ;;
 SUB LR4 LR4 LR10 ; INC LR3 {{ k }} ;;
 {{ tag }}_advance:
 {% endif %}
 {% endif %}
{% endmacro %}
{# Multiply two-piece factors using the fourth cyclic slot for the transient. #}
{% macro affine(ds,advance,prefetch=false,ready=false) %}
 {% if not prefetch %}SET LR10 LR11 ; LD.MULT R0 LR10 {{ cr.gamma }} ;;{% elif not ready %}SET LR10 LR11 ;;{% endif %}
 {# Multiply the hardware rsqrt by both weight pieces. #}
  {% for i in range(3) %}
    {{ mac('LR0','ADD.FIRST' if loop.first else 'ADD') }} ;;
   {{ mac('LR4') }}{% if not loop.last %} ; ADD LR10 LR10 {{ step }} ; LD.MULT R0 LR10 {{ cr.gamma }}{% else %} ; SET LR1 LR12 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR1{% endif %} ;;
 {% endfor %}
 LD.MULT R0 LR1 {{ cr.tmp }} ;;
 {{ scalar('SUB') }} ; INC LR1 1 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR1 ; LD.MULT.CYCLIC LR12 {{ cr.tmp }} LR15 ;;
 LD.MULT R0 LR9 {{ cr.tmp }} ;;
 {{ mac('LR15','ADD.FIRST') }} ; INC LR9 1 ; LD.MULT R1 LR9 {{ cr.tmp }} ;;
 {{ mac('LR15',src='R1') }} ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR15 ;;
 {{ mac('LR15') }} ; SET LR10 LR11 ; INC LR9 1 ; LD.MULT R0 LR10 {{ cr.beta }} ;;
  {% for i in range(3) %}
     {{ scalar() }}{% if not loop.last %} ; ADD LR10 LR10 {{ step }} ; LD.MULT R0 LR10 {{ cr.beta }}{% endif %} ;;
   {% endfor %}
      ACTIVATE.QUANTIZE {{act_out0|default('identity')}} {{ds}} {{cr.qf_out0}}.L {{cr.out0}} LR14 ;;
      INC LR14 1 ; {% if advance %}INC LR11 1 {% if k <= 2 %}; LD.MULT R0 LR11 {{ cr.gamma }}{% endif %}{% else %}ADD LR2 LR2 LR13{% endif %} ;;
{% endmacro %}

 {% for i in range(5) %}
 {% if i %}INC LR6 1 ;{% endif %} LD.LUT {{ i }} CR0 LR6 ;;
 {% endfor %}
 {# Stage the input directly in its channel-major lane layout. #}
 {% if false %}
 SET LR1 CR0 ; SET LR8 CR0 ;;
 {{number('LR8',stage)}}
 {% for i in range(3) %}ADD LR8 LR8 {{cr.M}} ;;{% endfor %}
 input_direct:
 LD.MULT R0 LR1 {{cr.in0}} ;;
 MULT.VE LR0 CR1 0 LR0 {{full}} {{iq}} ; ACC.ADD.FIRST ;;
 {{input_store(full)}}
 INC LR8 1 ; INC LR1 1 ;;
 BLT.S LR1 {{cr.M}} input_direct ;;
 {% elif false %}
 {# The view is column-major over the stored contiguous logical tensor. #}
 SET LR8 CR0 ;; {{number('LR8',stage)}}
 {% for i in range(3) %}ADD LR8 LR8 {{cr.M}} ;;{% endfor %}
 SET LR12 CR0 ; SET LR3 CR0 ; SET LR4 CR0 ;;
  {{number('LR9',rows)}} {{number('LR10',channels)}}
  SET LR14 LR10 ;; DEC LR14 1 ;;
 {{number('LR11',128)}}
  gather_row:
   {# Output's [d1,d0] order is the view's base-offset order. #}
   SET LR4 LR12 ; SET LR3 CR0 ;;
  gather_row_physical:
  BLT.S LR4 LR10 gather_row_ready ;;
  SUB LR4 LR4 LR10 ; INC LR3 {{k}} ; B gather_row_physical ;;
   gather_row_ready:
   {% if period3 %}
   {{ gather_three('gather_full', 128, full, true) }}
   {{ gather_three('gather_partial', channels - 128, tail) }}
   INC LR12 1 ;;
   BLT.S LR12 LR9 gather_row ;;
   {% else %}
   SET LR5 CR0 ; SET LR6 CR0 ;; DEC LR5 1 ;;
 SET LR1 LR3 ; SET LR2 LR4 ;;
 gather_channel:
  SET LR7 LR1 ; SET LR13 LR2 ;;
  {% if k <= 32 %}
  {% for i in range(k - 1) %}
  BLT.S LR13 LR11 gather_load ;;
  DEC LR13 128 ; INC LR7 1 ;;
  {% endfor %}
  {% else %}
  gather_lane:
  BLT.S LR13 LR11 gather_load ;;
  DEC LR13 128 ; INC LR7 1 ; B gather_lane ;;
  {% endif %}
  gather_load:
 LD.MULT R0 LR7 {{cr.in0}} ;;
  MULT.EE LR13 CR1 0 LR0 {{full}} {{iq}} ; AGG.SUM.FIRST LR5 {{cr.outtail}}.H ; INC LR5 1 ; INC LR6 1 ; ADD LR2 LR2 LR9 ; BEQ LR6 LR14 gather_tail ;;
  {% if (rows + channels - 1) // channels <= 32 %}
  {% for i in range((rows + channels - 1) // channels) %}
  BLT.S LR2 LR10 gather_decoded ;;
  SUB LR2 LR2 LR10 ; INC LR1 {{k}} ;;
  {% endfor %}
  {% else %}
  gather_decode:
  BLT.S LR2 LR10 gather_decoded ;;
  SUB LR2 LR2 LR10 ; INC LR1 {{k}} ; B gather_decode ;;
  {% endif %}
  gather_decoded:
 {% if k > 1 %}
 SET LR7 LR11 ;; DEC LR7 1 ;;
 BLT.S LR5 LR7 gather_channel ;;
 {{input_store(full)}}
 INC LR8 1 ; SET LR5 CR0 ;; DEC LR5 1 ;;
 {% endif %}
 B gather_channel ;;
 gather_tail:
 {{input_store(tail)}}
  INC LR8 1 ; INC LR12 1 ;;
  BLT.S LR12 LR9 gather_row ;;
  {% endif %}
 {% elif false %}
 {# Gather the strided logical pixels from the packed storage. #}
 SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
 {{number('LR8',stage)}}
 {% for i in range(3) %}ADD LR8 LR8 {{cr.M}} ;;{% endfor %}
 {{number('LR9',rows)}}
 {{number('LR10',channels)}}
 {{number('LR11',128)}}
 SET LR14 LR11 ;; DEC LR14 1 ;;
 {% set flat = in0_d1 % 16 == 0 and in0_d2 % 8 == 0 %}
 {% if not flat or rows//128 > 127 %}{{number('LR15',rows if not flat else rows//128)}}{% endif %}
 SET LR12 CR0 ;;
 input_pixel:
 {% if flat %}
 SET LR3 LR1 ; SET LR4 LR2 ; SET LR5 CR0 ;;
 {% else %}
 SET LR3 LR12 ; SET LR5 CR0 ;;
 {% endif %}
 DEC LR5 1 ; SET LR6 CR0 ;;
 input_channel:
 {% if not flat %}
 {# Decode a flat view offset through the padded physical pack groups. #}
 SET LR4 LR3 ; SET LR1 CR0 ;;
 {{number('LR7',in0_d1*in0_d2)}}
 {{number('LR13',((in0_d1+15)//16)*((16*in0_d2+127)//128))}}
 decode_batch:
 BLT.S LR4 LR7 decode_group_setup ;;
 SUB LR4 LR4 LR7 ; ADD LR1 LR1 LR13 ; B decode_batch ;;
 decode_group_setup:
 {{number('LR7',16*in0_d2)}}
 {{number('LR13',(16*in0_d2+127)//128)}}
 decode_group:
 BLT.S LR4 LR7 decode_row ;;
 SUB LR4 LR4 LR7 ; ADD LR1 LR1 LR13 ; B decode_group ;;
 decode_row:
 BLT.S LR4 LR11 decoded ;;
 DEC LR4 128 ; INC LR1 1 ; B decode_row ;;
 decoded:
 LD.MULT R0 LR1 {{cr.in0}} ;;
 {% else %}
 LD.MULT R0 LR3 {{cr.in0}} ;;
 {% endif %}
 MULT.EE LR4 CR1 0 LR0 {{full}} {{iq}} ; AGG.SUM.FIRST LR5 {{cr.outtail}}.H ; INC LR5 1 ; INC LR6 1 ;;
 BEQ LR6 LR10 input_tail ;;
 {% if not flat %}
 ADD LR3 LR3 LR15 ;;
 {% else %}
 {% if rows//128 > 127 %}ADD LR3 LR3 LR15 ;;{% elif rows//128 %}INC LR3 {{rows//128}} ;;{% endif %}
 {% if rows % 128 %}
 INC LR4 {{rows%128}} ;;
 BLT.S LR4 LR11 input_chunk ;;
 DEC LR4 128 ; INC LR3 1 ;;
 {% endif %}
 {% endif %}
 input_chunk:
 {% if k > 1 %}
 BNE LR5 LR14 input_channel ;;
 {{input_store(full)}}
 INC LR8 1 ; DEC LR5 128 ;;
 {% endif %}
 B input_channel ;;
 input_tail:
 {{input_store(tail)}}
 INC LR8 1 ; INC LR2 1 ; INC LR12 1 ;;
 BLT.S LR2 LR11 input_next ;;
 SET LR2 CR0 ; INC LR1 1 ;;
 input_next:
 BLT.S LR12 LR9 input_pixel ;;
 {% endif %}
 {% if direct_mean %}
 {# Fixed scratch addresses and cyclic indices stay live across rows. #}
 SET LR0 CR0 ; SET LR2 CR0 ;;
 SET LR3 CR0 ; SET LR5 CR0 ; SET LR8 CR0 ;;
 INC LR3 128 ; INC LR5 1 ; INC LR8 2 ;;
 SET LR4 LR3 ; SET LR6 CR0 ; SET LR7 CR0 ;;
 INC LR4 128 ; INC LR6 9 ; INC LR7 32 ;;
 SET LR9 CR0 ; SET LR10 CR0 ; SET LR11 CR0 ;;
 INC LR9 12 ; INC LR10 14 ; INC LR11 16 ;;
 SET LR12 CR0 ; SET LR13 CR0 ; SET LR14 CR0 ;;
 INC LR12 18 ; INC LR13 33 ; INC LR14 13 ;;
 ADD LR15 LR4 LR3 ;;
 row_loop:
 {{ scalar('ADD.FIRST','CR0') }} ; LD.MULT.CYCLIC LR2 {{cr.in0}} LR15 ;;
 MULT.RC.VE LR15 {{cr.mean_scale}} 0 LR0 {{tail}} {{iq}} ; AGG.SUM.FIRST LR0 {{tail}} ; ACTIVATE.QUANTIZE identity {{full}} {{q}} {{cr.tmp}} LR0 ;;
 LD.MULT R0 LR0 {{cr.tmp}} ;;
 {{scalar('SUB')}} ; ACTIVATE.QUANTIZE identity {{full}} {{q}} {{cr.tmp}} LR5 ; LD.MULT R1 LR0 {{cr.tmp}} ;;
 LD.MULT R0 LR5 {{cr.tmp}} ;;
 {{scalar('SUB')}} ; ACTIVATE.QUANTIZE identity {{full}} {{q}} {{cr.tmp}} LR8 ;;
 MULT.RC.VE LR15 CR1 0 LR0 {{full}} {{iq}} ; ACC.ADD.FIRST ;;
 MULT.EE LR3 CR1 0 LR0 {{full}} {{q}} ; ACC.SUB ;;
 MULT.EE LR0 CR1 0 LR0 {{full}} {{q}} ; ACC.SUB ; LD.MULT R0 LR8 {{cr.tmp}} ;;
 MULT.EE LR0 CR1 0 LR0 {{full}} {{q}} ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{tail}} {{q}} {{cr.tmp}} LR7 ;;
 LD.MULT R0 LR7 {{cr.tmp}} ;;
 {{scalar('SUB')}} ; ACTIVATE.QUANTIZE identity {{tail}} {{q}} {{cr.tmp}} LR13 ; LD.MULT.CYCLIC LR7 {{cr.tmp}} LR0 ;;
 MULT.RC.VS LR0 0 LR0 {{full}} {{q}} ; AGG.SUM.FIRST LR0 {{full}} ; LD.MULT R1 LR13 {{cr.tmp}} ;;
 {{ mac('LR0',src='R1') | replace('ACC.ADD','AGG.SUM LR0 ' ~ full) }} ; LD.MULT.CYCLIC LR13 {{cr.tmp}} LR3 ;;
 {{ mac('LR0',src='R1') | replace('ACC.ADD','AGG.SUM LR0 ' ~ full) }} ;;
 MULT.RC.VS LR3 0 LR0 {{full}} {{q}} ; AGG.SUM LR0 {{full}} ; ACTIVATE.QUANTIZE identity {{full}} {{q}} {{cr.tmp}} LR0 ; LD.MULT.CYCLIC LR0 {{cr.crow}} LR4 ;;
 LD.MULT R0 LR0 {{cr.tmp}} ;;
 {{scalar('SUB')}} ; ACTIVATE.QUANTIZE identity {{full}} {{q}} {{cr.tmp}} LR5 ;;
 LD.MULT R0 LR5 {{cr.tmp}} ;;
 {{scalar('SUB')}} ; ACTIVATE.QUANTIZE identity {{full}} {{q}} {{cr.tmp}} LR8 ; LD.MULT R0 LR0 {{cr.tmp}} ;;
 {% for ptr in ['LR5','LR8','LR0'] %}
 MULT.RC.VE LR4 LR0 0 LR0 {{full}} {{q}} ; ACC.ADD{% if loop.first %}.FIRST{% endif %} ; LD.MULT R0 {{ptr}} {{cr.epsilon if loop.last else cr.tmp}} ;;
 {% endfor %}
 {{scalar()}} ; ACTIVATE.QUANTIZE rsqrt {{full}} {{q}} {{cr.tmp}} LR9 ;;
 {# Keep the LUT seed and its square in cyclic slots. #}
 SET LR1 LR6 ; ACTIVATE.QUANTIZE identity {{full}} {{q}} {{cr.tmp}} LR6 ; LD.MULT.CYCLIC LR9 {{cr.tmp}} LR0 ;;
 LD.MULT R0 LR6 {{cr.tmp}} ;;
 {{scalar('SUB')}} ; INC LR1 1 ; ACTIVATE.QUANTIZE identity {{full}} {{q}} {{cr.tmp}} LR1 ;;
 LD.MULT R0 LR1 {{cr.tmp}} ;;
 {{scalar('SUB')}} ; INC LR1 1 ; ACTIVATE.QUANTIZE identity {{full}} {{q}} {{cr.tmp}} LR1 ;;
 MULT.RC.VS LR0 0 LR0 {{full}} {{q}} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{full}} {{q}} {{cr.tmp}} LR10 ;;
 LD.MULT R0 LR10 {{cr.tmp}} ; SET LR1 LR10 ;;
 {{scalar('SUB')}} ; INC LR1 1 ; ACTIVATE.QUANTIZE identity {{full}} {{q}} {{cr.tmp}} LR1 ; LD.MULT R1 LR10 {{cr.tmp}} ;;
 SET LR1 LR6 ; LD.MULT.CYCLIC LR6 {{cr.tmp}} LR3 ;;
 {{mac('LR3','ADD.FIRST','R1')}} ; SET LR1 LR10 ;;
 INC LR1 1 ; LD.MULT R0 LR1 {{cr.tmp}} ;;
 {{mac('LR3')}} ; SET LR1 LR6 ;;
 {% for i in range(2) %}
 INC LR1 1 ; LD.MULT.CYCLIC LR1 {{cr.tmp}} LR3 ;;
 {{mac('LR3',src='R1')}} ;;
 {{mac('LR3')}}{% if loop.last %} ; ACTIVATE.QUANTIZE identity {{full}} {{q}} {{cr.tmp}} LR11{% endif %} ;;
 {% endfor %}
 LD.MULT R0 LR11 {{cr.tmp}} ; SET LR1 LR11 ;;
 {{scalar('SUB')}} ; INC LR1 1 ; ACTIVATE.QUANTIZE identity {{full}} {{q}} {{cr.tmp}} LR1 ; LD.MULT R1 LR11 {{cr.tmp}} ;;
 {{mac('LR0','ADD.FIRST','R1')}} ; LD.MULT R0 LR1 {{cr.tmp}} ;;
 {{mac('LR0')}} ; ACTIVATE.QUANTIZE identity {{full}} {{q}} {{cr.tmp}} LR12 ;;
 LD.MULT R0 LR12 {{cr.tmp}} ; SET LR1 LR12 ;;
 {{scalar('SUB')}} ; INC LR1 1 ; ACTIVATE.QUANTIZE identity {{full}} {{q}} {{cr.tmp}} LR1 ; LD.MULT R1 LR12 {{cr.tmp}} ;;
 MULT.RC.VE LR0 CR1 0 LR0 {{full}} {{q}} ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{cr.tmp}} ;;
 MULT.RC.VE LR0 {{cr.half}} 0 LR0 {{full}} {{q}} ; ACC.ADD ;;
 MULT.VE LR3 {{cr.half}} 0 LR0 {{full}} {{q}} ; ACC.SUB ;;
 MULT.VE LR0 {{cr.half}} 0 LR0 {{full}} {{q}} ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{full}} {{q}} {{cr.tmp}} LR9 ;;
 LD.MULT R0 LR9 {{cr.tmp}} ;;
 {{scalar('SUB')}} ; ACTIVATE.QUANTIZE identity {{full}} {{q}} {{cr.tmp}} LR14 ; LD.MULT.CYCLIC LR9 {{cr.tmp}} LR0 ;;
 LD.MULT.CYCLIC LR14 {{cr.tmp}} LR4 ; SET LR1 CR0 ;;
 LD.MULT R0 LR0 {{cr.gamma}} ;;
 {% for i in range(3) %}
 {{mac('LR0','ADD.FIRST' if loop.first else 'ADD')}} ;;
 {{mac('LR4')}}{% if not loop.last %} ; INC LR1 1 ; LD.MULT R0 LR1 {{cr.gamma}}{% else %} ; ACTIVATE.QUANTIZE identity {{full}} {{q}} {{cr.tmp}} LR6{% endif %} ;;
 {% endfor %}
 LD.MULT R0 LR6 {{cr.tmp}} ; SET LR1 LR6 ;;
 {{scalar('SUB')}} ; INC LR1 1 ; ACTIVATE.QUANTIZE identity {{full}} {{q}} {{cr.tmp}} LR1 ; LD.MULT.CYCLIC LR6 {{cr.tmp}} LR4 ;;
 LD.MULT R0 LR7 {{cr.tmp}} ;;
 {{mac('LR4','ADD.FIRST')}} ; LD.MULT R1 LR13 {{cr.tmp}} ;;
 {{mac('LR4',src='R1')}} ; LD.MULT.CYCLIC LR1 {{cr.tmp}} LR4 ;;
 {{mac('LR4')}} ; SET LR1 CR0 ; LD.MULT R0 LR0 {{cr.beta}} ;;
 {% for i in range(3) %}
 {{scalar()}}{% if not loop.last %} ; INC LR1 1 ; LD.MULT R0 LR1 {{cr.beta}}{% endif %} ;;
 {% endfor %}
 ACTIVATE.QUANTIZE {{act_out0|default('identity')}} {{tail}} {{cr.qf_out0}}.L {{cr.out0}} LR2 ;;
 INC LR2 1 ;;
 BLT.S LR2 {{cr.M}} row_loop ;;
 HALT ;;
 {% else %}
 {{number('LR13',k)}}
 SET LR0 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
 INC LR3 128 ; SET LR14 CR0 ; SET LR8 CR0 ;;
 SET LR4 LR3 ; INC LR8 27 ; SET LR7 CR0 ;;
 INC LR4 128 ; INC LR7 32 ; SET LR12 CR0 ;;
 ADD LR15 LR4 LR3 ; INC LR12 9 ;;
row_loop:
{% if false %}
 {% if k <= 2 %}
   SET LR5 LR2 ; SET LR9 LR7 ;;
  {{inputptr()}}
 {{ scalar('ADD.FIRST','CR0') }} ; LD.MULT.CYCLIC LR5 {{ cr.tmp }} LR4 ;;
 {% for i in range(k) %}
 {% set ds = tail if loop.last else full %}
 MULT.RC.VE {{ 'LR4' if loop.first else 'LR15' }} CR1 0 LR0 {{ ds }} {{ iq }} ; AGG.SUM{% if loop.first %}.FIRST{% endif %} LR0 {{ ds }}{% if not loop.last %} ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.tmp }} LR15{% else %} ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR0 ; LD.MULT.CYCLIC LR0 {{ cr.crow }} LR0{% endif %} ;;
 {% endfor %}
 {% elif k <= 8 %}
 {# Keep the first two input chunks resident across the mean reduction. #}
 SET LR5 LR2 ; SET LR9 LR7 ; ADD LR6 LR2 {{ step }} ;;
 {{inputptr()}}
 LD.MULT.CYCLIC LR5 {{ cr.tmp }} LR4 ;;
 MULT.RC.VE LR4 CR1 0 LR0 {{ full }} {{ iq }} ; AGG.SUM.FIRST LR0 {{ full }} ; INC LR5 1 ; DEC LR6 1 ; LD.MULT.CYCLIC LR5 {{ cr.tmp }} LR15 ;;
 MULT.RC.VE LR15 CR1 0 LR0 {{ full }} {{ iq }} ; AGG.SUM LR0 {{ full }} ; INC LR5 1 ;;
 {% for i in range(2,k) %}
 {{ sum_chunk(tail if loop.last else full) }}{% if loop.last %} ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR0 ; LD.MULT.CYCLIC LR0 {{ cr.crow }} LR0{% else %} ; INC LR5 1{% endif %} ;;
 {% endfor %}
 {% else %}
    SET LR5 LR2 ; SET LR9 LR7 ;;
  {{inputptr()}}
  ADD LR6 LR5 {{step}} ;;
 {{ scalar('ADD.FIRST','CR0') }} ; DEC LR6 1 ;;
 {{ sum_chunk(full,true) }} ;;
 INC LR5 1 ;;
sum_loop:
 BEQ LR5 LR6 sum_tail ;;
 {{ sum_chunk(full) }} ; INC LR5 1 ; B sum_loop ;;
sum_tail:
 {{ sum_chunk(tail) }} ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR0 ; LD.MULT.CYCLIC LR0 {{ cr.crow }} LR0 ;;
  {% endif %}
 {% endif %}
   {% if k == 1 %}
    {# A CR scalar carries its own format. Scale before reducing so the
       exact power-of-two reciprocal needs no intermediate sum store. #}
    {{scalar('ADD.FIRST','CR0')}} ; SET LR9 LR7 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR4 ;;
    MULT.RC.VE LR4 {{cr.mean_scale if direct_mean else 'CR1'}} 0 LR0 {{tail}} {{iq}} ; AGG.SUM.FIRST LR0 {{tail}} ;;
   {% else %}
   SET LR5 LR2 ; SET LR9 LR7 ;;
    ADD LR6 LR5 {{step}} ;; DEC LR6 1 ;;
  {{scalar('ADD.FIRST','CR0')}} ;;
  {% macro sum_pair(ds) %}
  LD.MULT R0 LR5 {{cr.in0}} ;;
  MULT.VE LR0 CR1 0 LR0 {{ds}} {{iq}} ; AGG.SUM LR0 {{ds}} ;;
  {% endmacro %}
  {% if k > 1 %}
  mean_chunks:
  {{sum_pair(full)}}
  INC LR5 1 ;; BLT.S LR5 LR6 mean_chunks ;;
  {% endif %}
   {{sum_pair(tail)}}
   {% endif %}
    {% if not direct_mean %}{{ average() }}{% endif %}
 SET LR1 LR8{% if k > 1 %} ; SET LR5 LR2{% endif %} ;;
   {% if false %}
  {% if k <= 2 %}
  {{ encode('LR1',3) }}
   DEC LR1 1 ;; DEC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR0 ;;
  {% for i in range(k) %}{{ center_cached(tail if loop.last else full,not loop.last,'LR4' if loop.first else 'LR15') }}{% endfor %}
 {% elif k <= 8 %}
   {{ encode('LR1',3) }}
   DEC LR1 1 ;; DEC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR0 ;;
  {{ center_cached(full,true,'LR4') }}
  {{ center_cached(full,true,'LR15') }}
  INC LR9 1 ; INC LR5 2 ;;
  {% for i in range(2,k) %}
  {{ center(tail if loop.last else full,not loop.last) }}
  {% if not loop.last %}INC LR9 1 ;;{% endif %}
  {% endfor %}
 {% else %}
 {{ encode('LR1',3) }}
center_loop:
 BEQ LR5 LR6 center_tail ;;
 {{ center(full,true) }}
 INC LR9 1 ; B center_loop ;;
center_tail:
  {{ center(tail,false) }}
  {% endif %}
  {% endif %}
  {{ encode('LR1',3) }}
  {% if k > 1 and k <= 8 %}
  {% for i in range(k-1) %}
  {{center(full,true)}}
  INC LR9 1 ;;
  {% endfor %}
  {% elif k > 1 %}
  center_chunks:
  {{center(full,true)}}
  INC LR9 1 ; BLT.S LR5 LR6 center_chunks ;;
  {% endif %}
  {{center(tail,false)}}
  {% if false %}
  SET LR9 LR7 ; SET LR5 LR2 ; {{ scalar('ADD.FIRST','CR0') }}{% if k <= 2 %} ; LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR0{% endif %} ;;
 {% if k <= 2 %}
  {% for i in range(k) %}{{ variance(loop.first,not loop.last) }}{% if loop.last %} ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR0 ; LD.MULT.CYCLIC LR0 {{ cr.crow }} LR0{% endif %} ;;{% endfor %}
  {% elif k <= 8 %}
  {% for i in range(k) %}{{ variance(loop.first) }} ;;{% endfor %}
  {% else %}
  {{ variance(true) }} ; INC LR5 1 ;;
variance_loop:
  {{ variance() }} ; INC LR5 1 ; BLT.S LR5 LR6 variance_loop ;;
 {% endif %}
  {% if k > 2 %}LD.MULT.CYCLIC LR0 {{ cr.crow }} LR0 ;;{% endif %}
  {% endif %}
   SET LR9 LR7{% if k > 1 %} ; SET LR5 CR0{% endif %} ;;
  {% if k > 1 %}
  {{variance(true)}} ; INC LR5 1 ;;
  {% if k > 2 %}
  variance_chunks:
   {{variance()}} ; INC LR5 1 ;;
   BLT.S LR5 LR13 variance_chunks ;;
  {% else %}
  {{variance()}} ;;
  {% endif %}
  {% else %}
  {{variance(true)}} ;;
  {% endif %}
  {{ average() }}
  LD.MULT R0 LR0 {{ cr.epsilon }} ; SET LR1 CR0 ;;
  {{ scalar() }} ; INC LR1 12 ; ACTIVATE.QUANTIZE rsqrt {{ full }} {{ q }} {{ cr.tmp }} LR1 ;;
  SET LR5 CR0 ; SET LR6 CR0 ; SET LR7 CR0 ;;
  INC LR5 12 ; INC LR6 9 ; INC LR7 14 ;;
  SET LR9 CR0 ; SET LR10 CR0 ;;
  INC LR9 16 ; INC LR10 18 ; SET LR1 LR6 ;;
  {{ encode('LR1',3) }}
   {{ newton(1) }} {% if not direct_mean %}{{ newton(2) }}{% endif %}
  SET LR4 CR0 ;; INC LR4 128 ;; INC LR4 128 ;;
  SET LR1 LR5 ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR0 ;;
  INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR4 ; SET LR11 CR0 ; SET LR7 CR0 ;;
  INC LR7 32 ; SET LR8 CR0 ; SET LR12 CR0 ;;
  INC LR8 27 ; INC LR12 9 ; SET LR9 LR7 ;;
  {% if k <= 2 %}SET LR10 CR0{% else %}SET LR5 LR2{% endif %} ;;
  {% if k > 8 %}ADD LR6 LR2 {{ step }} ;; DEC LR6 1 ;;{% endif %}
  {% if k <= 2 %}LD.MULT R0 LR0 {{ cr.gamma }} ;;{% endif %}
 {% if k <= 2 %}
 {% for i in range(k) %}{{ affine(tail if loop.last else full,not loop.last,true,loop.first) }}{% endfor %}
  {% elif k <= 8 %}
  {% for i in range(k) %}{{ affine(tail if loop.last else full,not loop.last) }}{% endfor %}
  {% else %}
 affine_loop:
 BEQ LR5 LR6 affine_tail ;;
 {{ affine(full,true) }} INC LR5 1 ; B affine_loop ;;
affine_tail:
 {{ affine(tail,false) }}
 {% endif %}
   BLT.S LR2 {{ cr.M }} row_loop ;;
   HALT ;;
   {% endif %}
   {% if false %}
   {% if true %}
   {# Results are staged in logical [d0,d1,channel] order; output rows
      interchange d0 and d1 without changing the lane dimension. #}
   SET LR8 CR0 ; {{number('LR4',stage)}}
   {{number('LR12',out0_d0)}} {{number('LR14',out0_d1)}}
   SET LR15 CR0 ;;
   output_dim1:
   SET LR13 CR0 ; SET LR9 LR4 ;;
   output_dim0:
   SET LR11 LR9 ; SET LR5 CR0 ;;
   output_chunk:
   ADD LR6 LR11 {{cr.M}} ; LD.MULT R0 LR11 {{cr.tmp}} ;;
   {{scalar('ADD.FIRST')}} ; LD.MULT R0 LR6 {{cr.tmp}} ;;
   ADD LR6 LR6 {{cr.M}} ; {{scalar('ADD')}} ; LD.MULT R0 LR6 {{cr.tmp}} ;;
   {{scalar('ADD')}} ;;
   {% if k > 1 %}
   INC LR5 1 ;;
   {{number('LR7',k)}}
   BEQ LR5 LR7 output_tail ;;
   ACTIVATE.QUANTIZE {{act_out0|default('identity')}} {{full}} {{cr.qf_out0}}.L {{cr.out0}} LR8 ;;
   INC LR8 1 ; INC LR11 1 ; B output_chunk ;;
   output_tail:
   {% endif %}
   ACTIVATE.QUANTIZE {{act_out0|default('identity')}} {{tail}} {{cr.qf_out0}}.L {{cr.out0}} LR8 ;;
   INC LR8 1 ;;
   {{number('LR7',out0_d1*k)}}
    ADD LR9 LR9 LR7 ; INC LR13 1 ;;
    BLT.S LR13 LR12 output_dim0 ;;
    INC LR4 {{k}} ; INC LR15 1 ;;
    BLT.S LR15 LR14 output_dim1 ;;
   HALT ;;
   {% else %}
   SET LR8 CR0 ;;
   {{number('LR4',stage)}}
   {{number('LR12',k)}}
   {{number('LR14',out0_d0*out0_d2*((out0_d1+127)//128))}}
   batch_out:
   SET LR9 LR4 ; SET LR0 CR0 ; SET LR1 CR0 ;;
   SET LR15 CR0 ; SET LR13 CR0 ;;
   channel_out:
   SET LR11 LR9 ; SET LR5 CR0 ;;
   tile_out:
   {% set tiles = (out0_d1+127)//128 %}
   {% macro tile(tag,count,ds) %}
     {{number('LR10',count)}}
     {% for piece in [2,1,0] %}
     SET LR6 LR11 ; SET LR2 CR0 ; SET LR7 CR0 ;;
     {% for i in range(piece) %}ADD LR6 LR6 {{cr.M}} ;;{% endfor %}
     LD.MULT R0 LR6 {{cr.tmp}} ; DEC LR7 1 ; DEC LR10 3 ;;
     {% if count == 1 %}B last_{{tag}}_{{piece}} ;;{% endif %}
     gather_{{tag}}_{{piece}}:
     MULT.EE LR0 CR1 0 LR2 {{full}} {{q}} ; AGG.SUM{% if loop.first %}.FIRST{% endif %} LR7 {{cr.outtail}}.H ; INC LR7 1 ; INC LR6 {{k*out0_d0}} ; LD.MULT R0 LR6 {{cr.tmp}} ; BLT.S LR7 LR10 gather_{{tag}}_{{piece}} ;;
     last_{{tag}}_{{piece}}:
     MULT.EE LR0 CR1 0 LR2 {{full}} {{q}} ; AGG.SUM{% if loop.first %}.FIRST{% endif %} LR7 {{cr.outtail}}.H ; INC LR7 1 ; INC LR10 3 ;;
     {% endfor %}
     ACTIVATE.QUANTIZE {{act_out0|default('identity')}} {{ds}} {{cr.qf_out0}}.L {{cr.out0}} LR8 ;;
     INC LR8 1 ; INC LR6 {{k*out0_d0}} ;;
     SET LR11 LR6 ;;
   {% endmacro %}
   {% if tiles > 1 %}
   {{number('LR7',tiles-1)}}
   BEQ LR5 LR7 tail_tile ;;
   {{tile('full',128,full)}}
   INC LR5 1 ; B tile_out ;;
   tail_tile:
   {% endif %}
   {{tile('tail',(out0_d1-1)%128+1,cr.outtail ~ '.L')}}
   INC LR15 1 ;;
   {{number('LR7',out0_d2)}}
   BEQ LR15 LR7 next_batch ;;
   INC LR0 1 ; INC LR13 1 ;;
   {{number('LR7',128)}}
   BLT.S LR13 LR7 channel_out ;;
   SET LR0 CR0 ; SET LR1 CR0 ; SET LR13 CR0 ;;
   INC LR9 1 ;;
   B channel_out ;;
   next_batch:
   ADD LR4 LR4 LR12 ; BLT.S LR8 LR14 batch_out ;;
    HALT ;;
   {% endif %}
   {% endif %}
