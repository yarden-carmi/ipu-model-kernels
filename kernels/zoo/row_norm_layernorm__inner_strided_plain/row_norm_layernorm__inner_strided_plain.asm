{% if false %}
{% include 'fork.asm' %}
{% else %}
 {% set cr = dict(in0=cr.in0, out0=cr.out0, qf_in0=cr.qf_in0, qf_out0=cr.qf_out0, gamma=cr.gamma, beta=cr.beta, scalars=cr.scalars, epsilon=cr.scalars, half=cr.cC, tmp=cr.tmp, qf_gamma=cr.c128, ds_pair=cr.ds1, M=cr.dsl, lut_rsqrt=cr.lut_rsqrt) %}
{% set q = cr.qf_gamma ~ '.L' %}
{% set iq = cr.qf_in0 ~ '.L' %}
{% set full = cr.ds_pair ~ '.H' %}
{% set tail = cr.ds_pair ~ '.L' %}
{% set k = (channels + 127) // 128 %}
{% set tiled = in0_d0 == 1 and channels % 128 == 0 and rows % 4 == 0 and rows >= 128 and rows // 128 < 255 %}
 {% set phase_scatter = tiled and rows % 128 == 92 %}
 {% if phase_scatter %}
 # PC 1..32: each word advances from source phase p to p+1 while
 # loading the row required by phase p+2.
 B setup ;;
 phase_ring:
 {% for p in range(32) %}
 {% set prev = (p * 92) % 128 %}
 {% set curr = (prev + 92) % 128 %}
   MULT.VE LR7 CR1 0 LR7 {{ full }} {{ iq }} ; ACC.RESHAPE LRD0 LRD2 4 ; ADDBI LRD0 {{ curr-prev }} ; ADDBI LRD2 2 ; INC LR4 {{ rows//128 + (1 if curr >= 36 else 0) }} ; LD.MULT R0 LR4 {{cr.in0}} ; BGE.S LR2 LR12 phase_last_{{p}} ;;
 {% endfor %}
 B phase_ring ;;
 # Peel the last channel without an out-of-bounds lookahead. The exit
 # knows the source phase, so it can advance directly to the next tile.
 {% for p in range(32) %}
 {% set curr = ((p+1)*92) % 128 %}
 {% set last = (curr+92) % 128 %}
 phase_last_{{p}}:
 MULT.VE LR7 CR1 0 LR7 {{full}} {{iq}} ; ACC.RESHAPE LRD0 LRD2 4 ; ADDBI LRD0 {{last-curr}} ; ADDBI LRD2 2 ; INC LR4 {{rows//128 + (1 if last >= 36 else 0)}} ; B phase_store_{{1 if last >= 36 else 0}} ;;
 {% endfor %}
 setup:
{% endif %}
{% macro at(r,n) %}
 SET {{ r }} CR0 ;;
 {% for off in range(0,n,255) %}INC {{ r }} {{ [n-off,255]|min }} ;;{% endfor %}
{% endmacro %}
{% macro ld(n,src=cr.tmp,reg='R0') %}
 {{ at('LR10',n + (57+3*k if src == cr.gamma else 0)) }} LD.MULT {{ reg }} LR10 {{ cr.tmp if src == cr.gamma else src }} ;;
{% endmacro %}
{% macro cy(n,slot='LR0',src=cr.tmp) %}
 {{ at('LR10',n) }} LD.MULT.CYCLIC LR10 {{ src }} {{ slot }} ;;
{% endmacro %}
{% macro vec(op='ADD',scalar='CR1',fmt=q) %}
 MULT.VE LR0 {{ scalar }} 0 LR0 {{ full }} {{ fmt }} ; ACC.{{ op }}
{% endmacro %}
{% macro mac(slot='LR0',op='ADD',reg='R0') %}
  MULT.RC.VV {{ slot }} {{ reg }} 0 LR0 {{ full }} {{ q }} ; ACC.{{ op }}
{% endmacro %}
{% macro save(n,pieces=2,ds=full) %}
 {{ at('LR10',n) }} ACTIVATE.QUANTIZE identity {{ ds }} {{ q }} {{ cr.tmp }} LR10 ;;
 {% for p in range(pieces-1) %}
 LD.MULT R0 LR10 {{ cr.tmp }} ;;
 {{ vec('SUB') }} ; INC LR10 1 ; ACTIVATE.QUANTIZE identity {{ ds }} {{ q }} {{ cr.tmp }} LR10 ;;
 {% endfor %}
{% endmacro %}
{% macro average() %}
 {{ save(48,3) }}
 {% for i in range(3) %}{{ cy(53+3*k+i,'LR0') }}
 {% for j in range(3) %}{{ ld(48+j) }}
 MULT.RC.VE LR0 LR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD{% if i == 0 and j == 0 %}.FIRST{% endif %} ;;
 {% endfor %}{% endfor %}
{% endmacro %}
{% macro product(a,b) %}
 {% for i in range(2) %}{{ cy(a+i) }}
  {% for j in range(2) %}{{ ld(b+j) }}{{ mac('LR0','ADD.FIRST' if i == 0 and j == 0 else 'ADD') }} ;;{% endfor %}{% endfor %}
{% endmacro %}
 {% macro convert(src,count,start,label) %}
 SET LR1 CR0 ; {{ at('LR2',start) }} {{ at('LR3',count) }}
 convert_{{ label }}:
 LD.MULT R0 LR1 {{ src }} ;;
 MULT.VE LR0 CR1 0 LR0 {{ full }} {{ iq }} ; ACC.ADD.FIRST ; INC LR1 1 ;;
 ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR2 ; DEC LR3 1 ;;
 INC LR2 1 ; BNE LR3 CR0 convert_{{ label }} ;;
 {% endmacro %}
 SET LR0 CR0 ;;
 {% for i in range(5) %}{% if i %}INC LR0 1 ; {% endif %}LD.LUT {{ i }} {{ cr.lut_rsqrt }} LR0 ;;{% endfor %}
 SET LR0 CR0 ;;
 {{ convert(cr.beta,3*k,53,'beta') }}
 {{ convert(cr.scalars,4,53+3*k,'scalars') }}
 {{ convert(cr.gamma,3*k,57+3*k,'gamma') }}
 SET LR0 CR0 ;; INC LR0 4 ; LD.MULT R0 LR0 {{ cr.epsilon }} ;; SET LR0 CR0 ;;
 SET LR9 CR0 ; SET LR15 CR0 ; SET LR8 CR0 ;; INC LR15 128 ;;
 {% if tiled %}DEC LR9 1 ;;{% endif %}
 {% if in0_d0 == 1 and channels % 128 == 0 and rows % 128 %}
 {{ at('LR12',128 - rows % 128) }}
 {% endif %}
row_loop:
 {% if tiled %}
 # Four logical rows share each source load. A tile has 32 channels,
 # with four adjacent row values per channel.
 SET LR10 LR8 ;;
 INC.MODP2 LR10 CR0 2 ;;
 BNZ LR10 unpack_tiles ;;
 SET LR13 LR8 ; SET LR4 CR0 ;;
 tile_initial_lane:
 BLT.S LR13 LR15 tile_initial_done ;;
 SUB LR13 LR13 LR15 ; INC LR4 1 ; B tile_initial_lane ;;
  tile_initial_done:
 {% if phase_scatter %}
  # Invert lane = 92 * phase mod 128 to calculate the ring entry PC.
 ADD LR10 LR13 LR13 ; SET LR0 CR0 ; SET LR1 CR15 ;;
 ADD LR10 LR10 LR10 ; ADDB LRD0 LR13 ; SET LR6 CR0 ;;
  ADD LR10 LR10 LR10 ; INC LR6 {{ 57+6*k }} ; SET LR14 CR0 ;;
   SUB LR10 LR10 LR13 ; INC LR14 {{ 57+14*k-2 }} ; SET LR7 CR0 ;;
 INC.MODP2 LR10 CR0 7 ; SET LR5 CR1 ;;
  # Decode the five bits of the aligned residue without a linear countdown.
  SET LR11 CR0 ;;
  INC LR11 64 ;;
  {% for bit in [64,32,16,8,4] %}
  {% if not loop.last %}DEC LR11 {{bit//2}} ; {% endif %}BLT.S LR10 LR11 phase_bit_{{bit}} ;;
  DEC LR10 {{bit}} ; INC LR5 {{bit//4}} ;;
  phase_bit_{{bit}}:
  {% endfor %}
  # Branches see the old LR2. Its low four bytes reach 58 on entry
  # to the 30th ring word, which loads channel 31 before exiting.
  SET LR12 CR0 ; SET LR11 CR0 ;;
  ADDBI LRD12 22 ; INC LR11 {{ rows//128 }} ;;
  SET LR13 CR15 ;;
  ADDBI LRD12 36 ;;
  BLT.S LR1 LR13 tile_begin ;;
  INC LR11 1 ;;
  tile_begin:
  # Pack the four rows as even/odd columns in two 64-lane halves.
  # The lower reshape bytes count channels while the upper bytes scatter.
  SET LR2 CR0 ; SET LR3 CR14 ; LD.MULT R0 LR4 {{cr.in0}} ;;
  MULT.VE LR7 CR1 0 LR7 {{full}} {{iq}} ; ACC.RESHAPE LRD0 LRD2 4 ; ADD LR4 LR4 LR11 ; LD.MULT R0 LR4 {{cr.in0}} ; BR LR5 ;;
 {% for wrap in range(2) %}
 phase_store_{{wrap}}:
 ADDBI LRD0 {{ -36 if wrap else 92 }} ; ACTIVATE.QUANTIZE identity {{full}} {{iq}} {{cr.tmp}} LR6 ;;
 INC LR6 2 ; BLT.S LR6 LR14 tile_begin ;;
 B unpack_tiles ;;
 {% endfor %}
 {% else %}
  SET LR0 CR0 ; SET LR1 CR15 ; SET LR5 LR13 ;;
 ADDB LRD0 LR13 ; SET LR6 CR0 ;;
  INC LR6 {{ 57+6*k }} ; SET LR14 CR0 ;;
  INC LR14 {{ 57+14*k-1 }} ; SET LR11 CR15 ;;
 ADDBI LRD10 {{ (128-rows%128) if rows%128 else 127 }} ; SET LR12 CR0 ;;
 INC LR12 15 ; SET LR7 CR0 ;;
 tile_begin:
 SET LR2 CR0 ; SET LR3 CR14 ; SET LR10 CR0 ; LD.MULT R0 LR4 {{ cr.in0 }} ;;
 {% for h in range(2) %}
 tile_scatter_{{h}}:
 MULT.VE LR7 CR1 0 LR7 {{ full }} {{ iq }} ; ACC.RESHAPE LRD0 LRD2 4 ; INC LR4 {{ (rows+127) // 128 }} ; INC LR10 1 ; BLT.S LR1 LR11 tile_no_carry_{{h}} ;;
 {% if rows % 128 %}
 ADDBI LRD0 {{ rows%128-128 }} ; LD.MULT R0 LR4 {{ cr.in0 }} ; ADDBI LRD2 2 ; BLT.S LR10 LR12 tile_scatter_{{h}} ;;
 B tile_last_{{h}} ;;
 {% endif %}
 tile_no_carry_{{h}}:
 {% if rows % 128 %}DEC LR4 1 ; ADDBI LRD0 {{ rows%128 }} ;{% endif %} ADDBI LRD2 2 ; LD.MULT R0 LR4 {{ cr.in0 }} ; BLT.S LR10 LR12 tile_scatter_{{h}} ;;
 tile_last_{{h}}:
 MULT.VE LR7 CR1 0 LR7 {{ full }} {{ iq }} ; ACC.RESHAPE LRD0 LRD2 4 ; INC LR4 {{ (rows+127) // 128 }} ; BLT.S LR1 LR11 tile_last_no_carry_{{h}} ;;
 {% if rows % 128 %}ADDBI LRD0 {{ rows%128-128 }} ; B tile_half_done_{{h}} ;;
 tile_last_no_carry_{{h}}:
 DEC LR4 1 ; ADDBI LRD0 {{ rows%128 }} ;;
 {% endif %}
 tile_half_done_{{h}}:
  {% if not loop.last %}SET LR10 CR0 ; ADDBI LRD2 34 ; LD.MULT R0 LR4 {{ cr.in0 }} ;;{% endif %}
 {% endfor %}
  ACTIVATE.QUANTIZE identity {{ full }} {{ iq }} {{ cr.tmp }} LR6 ; SET LR0 CR0 ;;
 LD.MULT R0 LR6 {{ cr.tmp }} ;;
 {{ vec('SUB','CR1',iq) }} ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR6 ; INC LR6 1 ;;
 INC LR6 1 ; BLT.S LR6 LR14 tile_begin ;;
 {% endif %}
 unpack_tiles:
 SET LR6 CR0 ; SET LR14 CR0 ; SET LR13 LR8 ;;
 INC.MODP2 LR13 CR0 2 ; INC LR8 1 ; INC LR14 {{ 2*k-1 }} ;;
 SET LR0 CR0 ; SET LR5 CR0 ;;
  INC LR5 {{ 57+6*k }} ;;
 {% for r in range(4) %}
 {% if r < 3 %}BNZ LR13 unpack_skip_{{r}} ;;{% endif %}
 unpack_chunk_{{r}}:
 {% if phase_scatter %}
 SET LR10 LR5 ; SET LR11 CR0 ; LD.MULT R0 LR5 {{cr.tmp}} ;;
 {% for c in range(k) %}
 {% for j in range(4) %}
 MULT.VE LR0 CR1 0 LR0 {{full}} {{iq}} ; ACC.STRIDE 64 {{ 'on_inv' if r%2 else 'on' }} {{ 'on_inv' if r//2 else 'on' }} LR11{% if j or c %} ; INC LR11 1{% endif %}{% if c and j == 0 %} ; INC LR6 2{% endif %}{% if j == 3 %} ; ACTIVATE.QUANTIZE identity {{full}} {{iq}} {{cr.tmp}} LR6{% endif %}{% if j != 3 or c != k-1 %} ; INC LR10 2 ; LD.MULT R0 LR10 {{cr.tmp}}{% endif %} ;;
 {% endfor %}
 {% endfor %}
 {% else %}
 {% for fmt in ([iq] if phase_scatter else [iq,q]) %}
 {% if loop.first %}
 SET LR10 LR5 ; SET LR11 CR0 ; LD.MULT R0 LR5 {{cr.tmp}} ;;
 {% else %}
 ADD LR10 LR5 CR1 ; SET LR11 CR0 ; INC LR6 1 ; LD.MULT R0 LR10 {{cr.tmp}} ;;
 {% endif %}
 {% for j in range(4) %}
  MULT.VE LR0 CR1 0 LR0 {{ full }} {{ fmt }} ; ACC.STRIDE {{64 if phase_scatter else 32}} {{ 'on_inv' if r%2 else 'on' }} {{ 'on_inv' if r//2 else 'on' }} LR11 {% if not loop.last %}; INC LR10 2 ; LD.MULT R0 LR10 {{ cr.tmp }}{% else %}; ACTIVATE.QUANTIZE identity {{full}} {{fmt}} {{cr.tmp}} LR6{% endif %}{% if not loop.first %}; INC LR11 1{% endif %} ;;
 {% endfor %}
 {% endfor %}
 INC LR6 {{ 2 if phase_scatter else 1 }} ; INC LR5 8 ; BLT.S LR6 LR14 unpack_chunk_{{r}} ;;
 {% endif %}
 B unpack_done ;;
 {% if r < 3 %}unpack_skip_{{r}}: DEC LR13 1 ;;{% endif %}
 {% endfor %}
 unpack_done:
 SET LR0 CR0 ;;
 {% macro cached(slot,op='ADD',r='R0') %}
 MULT.RC.VV {{slot}} {{r}} 0 LR0 {{full}} {{q}} ; ACC.{{op}}
 {% endmacro %}
 {% macro repeat_scalar(slot,op='ADD') %}
 MULT.RC.VE {{slot}} CR1 0 LR0 {{full}} {{q}} ; ACC.{{op}}
 {% endmacro %}
 {% macro tiled_average() %}
 {% if channels in [128,256,512,1024] %}
 SET LR10 CR0 ; SET LR7 CR0 ;;
 INC LR7 48 ; ACTIVATE.QUANTIZE identity {{full}} {{q}} {{cr.tmp}} LR7 ;;
 INC LR10 {{53+3*k}} ; LD.MULT.CYCLIC LR10 {{cr.tmp}} LR0 ;;
 LD.MULT R0 LR7 {{cr.tmp}} ;;
 {{ vec('SUB') }} ; INC LR7 1 ; ACTIVATE.QUANTIZE identity {{full}} {{q}} {{cr.tmp}} LR7 ;;
 MULT.RC.VE LR0 LR0 0 LR0 {{full}} {{q}} ; ACC.ADD.FIRST ; LD.MULT R0 LR7 {{cr.tmp}} ;;
 MULT.RC.VE LR0 LR0 0 LR0 {{full}} {{q}} ; ACC.ADD ;;
 {% else %}{{ average() }}{% endif %}
 {% endmacro %}
 SET LR6 CR0 ; LD.MULT R0 LR0 {{cr.tmp}} ; {{ vec('ADD.FIRST','CR0') }} ;;
 {% for i in range(k if phase_scatter else 2*k) %}
 MULT.VE LR0 CR1 0 LR0 {{full}} {{iq if phase_scatter or i%2 == 0 else q}} ; AGG.SUM{% if loop.first %}.FIRST{% endif %} LR0 {{full}} {% if not loop.last %}; INC LR6 {{ 2 if phase_scatter else 1 }} ; LD.MULT R0 LR6 {{cr.tmp}}{% endif %} ;;
 {% endfor %}
 {{ tiled_average() }}
 SET LR7 CR0 ;;
 INC LR7 51 ; ACTIVATE.QUANTIZE identity {{full}} {{q}} {{cr.tmp}} LR7 ;;
 LD.MULT R0 LR7 {{cr.tmp}} ;;
 {{ vec('SUB') }} ; SET LR10 LR7 ; INC LR7 1 ; ACTIVATE.QUANTIZE identity {{full}} {{q}} {{cr.tmp}} LR7 ;;
 LD.MULT.CYCLIC LR10 {{cr.tmp}} LR0 ; SET LR6 CR0 ; SET LR5 CR0 ;;
 LD.MULT.CYCLIC LR7 {{cr.tmp}} LR15 ;;
 INC LR5 23 ; LD.MULT R0 LR6 {{cr.tmp}} ; SET LR12 CR0 ;;
 INC LR12 {{ k-1 }} ; SET LR4 CR0 ;;
 {% for i in range(k) %}
 {{ vec('ADD.FIRST','CR1',iq) }} ; INC LR6 {{ 2 if phase_scatter else 1 }}{% if not phase_scatter %} ; LD.MULT R0 LR6 {{cr.tmp}}{% endif %} ;;
 {% if not phase_scatter %}{{ vec() }} ;;{% endif %}
 {{ repeat_scalar('LR0','SUB') }} ;;
  {{ repeat_scalar('LR15','SUB') }} ; INC LR5 1 ; ACTIVATE.QUANTIZE identity {{full}} {{q}} {{cr.tmp}} LR5 ;;
  LD.MULT R0 LR5 {{cr.tmp}} ;;
  {{ vec('SUB') }} ; INC LR5 1 ; ACTIVATE.QUANTIZE identity {{full}} {{q}} {{cr.tmp}} LR5 {% if not loop.last %}; {% if not phase_scatter %}INC LR6 1 ; {% endif %}LD.MULT R0 LR6 {{cr.tmp}}{% endif %} ;;
 {% endfor %}
  SET LR5 CR0 {% if not phase_scatter %}; {{ vec('ADD.FIRST','CR0') }}{% endif %} ;;
 INC LR5 24 ; LD.MULT.CYCLIC LR5 {{cr.tmp}} LR0 ;;
 {% for i in range(k) %}
 {% if phase_scatter %}
  MULT.RC.VS LR0 0 LR0 {{full}} {{q}} ; AGG.SUM{% if loop.first %}.FIRST{% endif %} LR0 {{full}} {% if not loop.last %}; INC LR5 2 ; LD.MULT.CYCLIC LR5 {{cr.tmp}} LR0{% endif %} ;;
 {% else %}
  MULT.RC.VS LR0 0 LR0 {{full}} {{q}} ; AGG.SUM LR0 {{full}} ; INC LR5 1 ; LD.MULT R0 LR5 {{cr.tmp}} ;;
  MULT.RC.VV LR0 R0 0 LR0 {{full}} {{q}} ; AGG.SUM LR0 {{full}} ; LD.MULT.CYCLIC LR5 {{cr.tmp}} LR15 ;;
  MULT.RC.VV LR0 R0 0 LR0 {{full}} {{q}} ; AGG.SUM LR0 {{full}} ;;
  MULT.RC.VS LR15 0 LR0 {{full}} {{q}} ; AGG.SUM LR0 {{full}} {% if not loop.last %}; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{cr.tmp}} LR0{% endif %} ;;
 {% endif %}
 {% endfor %}
 {% if phase_scatter and channels in [128,256,512,1024] %}
 # The reciprocal channel count is exact for these widths. One encoded
 # variance sum is sufficient for the direct reciprocal-square-root pass.
 SET LR7 CR0 ; SET LR11 LR15 ; SET LR2 CR1 ;;
 INC LR7 48 ; ACTIVATE.QUANTIZE identity {{full}} {{q}} {{cr.tmp}} LR7 ; INC LR11 128 ;;
 SET LR10 CR0 ; LD.MULT R0 LR7 {{cr.tmp}} ; INC LR2 1 ;;
 INC LR10 {{53+3*k}} ; LD.MULT.CYCLIC LR10 {{cr.tmp}} LR0 ;;
 MULT.RC.VE LR0 LR0 0 LR0 {{full}} {{q}} ; ACC.ADD.FIRST ; INC LR10 3 ; LD.MULT R0 LR10 {{cr.tmp}} ;;
 {% else %}
  {{ tiled_average() }}
  SET LR7 CR0 ; SET LR1 CR1 ; SET LR11 LR15 ;;
  INC LR7 {{56+3*k}} ; ADD LR2 LR1 LR1 ; INC LR11 128 ; LD.MULT R0 LR7 {{cr.tmp}} ;;
 {% endif %}
 {% if not phase_scatter %}
 {{ vec() }} ; ADD LR3 LR2 LR1 ; ADD LR4 LR2 LR2 ; ACTIVATE.QUANTIZE identity {{full}} {{q}} {{cr.tmp}} LR0 ;;
 LD.MULT R0 LR0 {{cr.tmp}} ; ADD LR5 LR4 LR1 ; ADD LR6 LR4 LR2 ;;
 {{ vec('SUB') }} ; ACTIVATE.QUANTIZE identity {{full}} {{q}} {{cr.tmp}} LR1 ;;
 {% endif %}
 {{ vec() }} ; ACTIVATE.QUANTIZE rsqrt {{full}} {{q}} {{cr.tmp}} LR2 {% if not phase_scatter %}; LD.MULT.CYCLIC LR0 {{cr.tmp}} LR15{% endif %} ;;
 {% if phase_scatter %}
 # Keep both linear residual corrections, but omit their product.
 LD.MULT.CYCLIC LR2 {{cr.tmp}} LR0 ; SET LR5 CR0 ; SET LR6 CR0 ;;
 {% else %}
 LD.MULT.CYCLIC LR2 {{cr.tmp}} LR0 ;;
 MULT.RC.VS LR0 0 LR0 {{full}} {{q}} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{full}} {{q}} {{cr.tmp}} LR3 ;;
 LD.MULT R0 LR3 {{cr.tmp}} ;;
 {{ vec('SUB') }} ; ACTIVATE.QUANTIZE identity {{full}} {{q}} {{cr.tmp}} LR4 ;;
 {{ cached('LR15','ADD.FIRST') }} ; LD.MULT R0 LR4 {{cr.tmp}} ;;
 {{ cached('LR15') }} ; LD.MULT.CYCLIC LR1 {{cr.tmp}} LR15 ;;
 {{ cached('LR15') }} ; LD.MULT R0 LR3 {{cr.tmp}} ;;
 {{ cached('LR15') }} ; ACTIVATE.QUANTIZE identity {{full}} {{q}} {{cr.tmp}} LR5 ;;
 LD.MULT R0 LR5 {{cr.tmp}} ;;
 {{ vec('SUB') }} ; ACTIVATE.QUANTIZE identity {{full}} {{q}} {{cr.tmp}} LR6 ; LD.MULT R0 LR4 {{cr.epsilon}} ;;
 {{ vec('ADD.FIRST','CR1',iq) }} ; LD.MULT R0 LR5 {{cr.tmp}} ;;
 {{ vec('SUB') }} ; LD.MULT R0 LR6 {{cr.tmp}} ;;
 {{ vec('SUB') }} ; ACTIVATE.QUANTIZE identity {{full}} {{q}} {{cr.tmp}} LR5 ;;
 LD.MULT R0 LR5 {{cr.tmp}} ;;
 {{ vec('SUB') }} ; ACTIVATE.QUANTIZE identity {{full}} {{q}} {{cr.tmp}} LR6 ;;
 {{ vec('ADD.FIRST',cr.half) }} ; LD.MULT R0 LR6 {{cr.tmp}} ;;
 {{ vec('ADD',cr.half) }} ; ACTIVATE.QUANTIZE identity {{full}} {{q}} {{cr.tmp}} LR5 ;;
 LD.MULT R0 LR5 {{cr.tmp}} ;;
 {{ vec('SUB') }} ; ACTIVATE.QUANTIZE identity {{full}} {{q}} {{cr.tmp}} LR6 ;;
 {{ cached('LR0','ADD.FIRST') }} ; LD.MULT R0 LR6 {{cr.tmp}} ;;
 {{ cached('LR0') }} ; LD.MULT R0 LR2 {{cr.tmp}} ;;
 {{ vec() }} ; ACTIVATE.QUANTIZE identity {{full}} {{q}} {{cr.tmp}} LR0 ;;
 LD.MULT R0 LR0 {{cr.tmp}} ;;
 {{ vec('SUB') }} ; ACTIVATE.QUANTIZE identity {{full}} {{q}} {{cr.tmp}} LR1 ; LD.MULT.CYCLIC LR0 {{cr.tmp}} LR0 ; SET LR10 LR1 ;;
 LD.MULT.CYCLIC LR10 {{cr.tmp}} LR15 ; SET LR5 CR0 ; SET LR6 CR0 ;;
 {% endif %}
 INC LR6 24 ; SET LR4 CR0 ;;
   INC LR5 {{57+3*k}} ; INC LR12 {{57+3*k}} ;;
   INC LR4 53 ; LD.MULT R0 LR5 {{cr.tmp}} ;;
   # Use the converted constants, not the original input-format bytes.
 {% if phase_scatter %}
 SET LR1 CR1 ; SET LR3 CR0 ;; INC LR3 {{k}} ;;
 tiled_affine_fast:
 {{ cached('LR0','ADD.FIRST') }} ; ADD LR7 LR5 LR3 ; LD.MULT R0 LR7 {{cr.tmp}} ;;
 {{ cached('LR0') }} ; ACTIVATE.QUANTIZE identity {{full}} {{q}} {{cr.tmp}} LR1 ; LD.MULT.CYCLIC LR6 {{cr.tmp}} LR11 ;;
 LD.MULT R0 LR1 {{cr.tmp}} ;;
 {{ vec('SUB') }} ; ADD LR10 LR1 CR1 ; ACTIVATE.QUANTIZE identity {{full}} {{q}} {{cr.tmp}} LR10 ;;
 {{ cached('LR11','ADD.FIRST') }} ; LD.MULT R1 LR10 {{cr.tmp}} ;;
 {{ cached('LR11','ADD','R1') }} ; INC LR6 1 ; LD.MULT.CYCLIC LR6 {{cr.tmp}} LR11 ;;
 {{ cached('LR11') }} ; INC LR6 1 ; LD.MULT R0 LR4 {{cr.tmp}} ; ADD LR7 LR4 LR3 ;;
 {{ vec() }} ; LD.MULT R0 LR7 {{cr.tmp}} ;;
 {{ vec() }} ; INC LR5 1 ; INC LR4 1 ; INC LR9 1 ; LD.MULT R0 LR5 {{cr.tmp}} ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{full}} {{cr.qf_out0}}.L {{cr.out0}} LR9 ; BLT.S LR5 LR12 tiled_affine_fast ;;
 {% else %}
    {% set affine_parts = 3 %}
  tiled_affine:
  {% for j in range(affine_parts) %}
   {{ cached('LR0','ADD.FIRST' if loop.first else 'ADD') }} ; {% if loop.first %}SET LR7 LR5 ; SET LR10 CR1{% else %}INC LR7 {{k}}{% endif %} ;;
    {{ cached('LR15') }} ; {% if not loop.last %}{% if loop.first %}INC LR7 {{k}} ; {% endif %}LD.MULT R0 LR7 {{cr.tmp}}{% else %}ACTIVATE.QUANTIZE identity {{full}} {{q}} {{cr.tmp}} LR10{% endif %} ;;
 {% endfor %}
 {% if phase_scatter %}
 LD.MULT R0 LR10 {{cr.tmp}} ;;
 LD.MULT.CYCLIC LR6 {{cr.tmp}} LR11 ;;
 {{ cached('LR11','ADD.FIRST') }} ; INC LR6 2 ; SET LR7 LR4 ; LD.MULT R0 LR4 {{cr.tmp}} ;;
 {% else %}
  LD.MULT R0 LR10 {{cr.tmp}} ;;
  {{ vec('SUB') }} ; INC LR10 1 ; ACTIVATE.QUANTIZE identity {{full}} {{q}} {{cr.tmp}} LR10 ; LD.MULT.CYCLIC LR6 {{cr.tmp}} LR11 ;;
  {{ cached('LR11','ADD.FIRST') }} ; LD.MULT R1 LR10 {{cr.tmp}} ;;
  {{ cached('LR11','ADD','R1') }} ; INC LR6 1 ; LD.MULT.CYCLIC LR6 {{cr.tmp}} LR11 ;;
  {{ cached('LR11') }} ;;
   {{ cached('LR11','ADD','R1') }} ; SET LR7 LR4 ; LD.MULT R0 LR4 {{cr.tmp}} ; INC LR6 1 ;;
 {% endif %}
  {% for j in range(affine_parts) %}
   {{ vec() }} {% if not loop.last %}; INC LR7 {{k}} ; LD.MULT R0 LR7 {{cr.tmp}}{% else %}; INC LR5 1 ; INC LR4 1 ; INC LR9 1 ; LD.MULT R0 LR5 {{cr.tmp}} ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{full}} {{cr.qf_out0}}.L {{cr.out0}} LR9 ; BLT.S LR5 LR12 tiled_affine{% endif %} ;;
  {% endfor %}
 {% endif %}
  {% elif in0_d0 == 1 and channels % 128 == 0 %}
  {% if rows % 4 != 0 or rows % 64 == 0 %}{{ at('LR7',127) }}{% endif %}
 SET LR13 LR8 ; SET LR4 CR0 ; INC LR8 1 ;;
 fast_initial_lane:
 BLT.S LR13 LR15 fast_initial_done ;;
 SUB LR13 LR13 LR15 ; INC LR4 1 ; B fast_initial_lane ;;
 fast_initial_done:
 SET LR6 CR0 ;;
 fast_chunk:
  SET LR0 CR0 ; SET LR1 CR0 ; SET LR5 CR0 ;;
  SET LR2 CR0 ; SET LR3 CR0 ;;
  {% set phase = namespace(period=128) %}
  {% for p in [64,32,16,8,4,2,1] %}{% if (rows * p) % 128 == 0 %}{% set phase.period = p %}{% endif %}{% endfor %}
  {% if 4 <= phase.period <= 32 and rows % 128 %}
  SET LR7 LR4 ; INC LR5 1 ; SET LR10 CR0 ; {{ vec('ADD.FIRST','CR0',iq) }} ; LD.MULT R0 LR7 {{ cr.in0 }} ;;
  SET LR12 CR0 ;;
  INC LR12 {{ phase.period }} ;;
  {% for off in range(0, rows * phase.period // 128, 255) %}INC LR10 {{ [255, rows * phase.period // 128 - off]|min }} ;;{% endfor %}
  fast_phase:
  {% for i in range(128 // phase.period) %}
  MULT.EE LR13 CR1 0 LR0 {{ full }} {{ iq }} ; ACC.RESHAPE LRD0 LRD2 7 ;
  {% if not loop.last %}
  {% if not loop.first %}ADDBI LRD2 {{ phase.period }} ;{% endif %}
  ADD LR14 {{ 'LR7' if loop.first else 'LR14' }} LR10 ; LD.MULT R0 LR14 {{ cr.in0 }} ;;
  {% else %}
  ADDBI LRD2 {{ phase.period }} ; INC LR7 {{ rows // 128 }} ;;
  {% endif %}
  {% endfor %}
   INC LR13 {{ rows % 128 }} ; ADDBI LRD2 {{ phase.period - 127 }} ;;
  BLT.S LR13 LR15 fast_phase_no_carry ;;
  SUB LR13 LR13 LR15 ; INC LR7 1 ;;
  fast_phase_no_carry:
  INC LR5 1 ; LD.MULT R0 LR7 {{ cr.in0 }} ; BLT.S LR5 LR12 fast_phase ;;
  {% for i in range(128 // phase.period) %}ADD LR4 LR4 LR10 ;;{% endfor %}
  {% else %}
  {{ vec('ADD.FIRST','CR0',iq) }} ; LD.MULT R0 LR4 {{ cr.in0 }} ;;
 fast_elem:
 # Detect carry using the current lane. Advance the lane in the load word
 # so the scatter still reads the current source element.
  MULT.EE LR13 CR1 0 LR0 {{ full }} {{ iq }} ; ACC.RESHAPE LRD0 LRD2 7 ; INC LR5 1 {% if rows // 128 %}; INC LR4 {{ rows // 128 }}{% endif %}{% if rows % 128 %} ; BLT.S LR13 LR12 fast_no_wrap{% endif %} ;;
 {% if rows % 128 %}
 SUB LR13 LR13 LR15 ; INC LR4 1 ;;
 fast_no_wrap:
 {% endif %}
 # The address is now wrapped. Feed the next multiply while advancing the
 # scatter index, and peel the final element to avoid an out-of-range read.
 LD.MULT R0 LR4 {{ cr.in0 }} ; ADDBI LRD2 1 {% if rows % 128 %}; INC LR13 {{ rows % 128 }} {% endif %}; BLT.S LR5 LR7 fast_elem ;;
  MULT.EE LR13 CR1 0 LR0 {{ full }} {{ iq }} ; ACC.RESHAPE LRD0 LRD2 7 {% if rows // 128 %}; INC LR4 {{ rows // 128 }}{% endif %}{% if rows % 128 %} ; BLT.S LR13 LR12 fast_chunk_end{% endif %} ;;
 {% if rows % 128 %}
 SUB LR13 LR13 LR15 ; INC LR4 1 ;;
  fast_chunk_end:
  {% endif %}
  {% endif %}
 ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR6 {% if rows % 128 and not (4 <= phase.period <= 32) %}; INC LR13 {{ rows % 128 }}{% endif %} ;;
 LD.MULT R0 LR6 {{ cr.tmp }} ;;
 {{ vec('SUB') }} ; INC LR6 1 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR6 ;;
 INC LR6 1 ; {{ at('LR10',2*k) }} BLT.S LR6 LR10 fast_chunk ;;
 {% else %}
 {% if in0_d0 == 1 %}
 SET LR12 LR8 ; SET LR4 CR0 ; INC LR8 1 ;;
 {% else %}
 # Convert output row index to the offset of the strided input view.
 SET LR10 LR9 ; SET LR7 CR0 ;;
 {% if k > 1 and rows > 128 %}
 {{ at('LR8',k*128) }}
divide_k_block:
 BLT.S LR10 LR8 divide_k ;;
 SUB LR10 LR10 LR8 ; INC LR7 128 ; B divide_k_block ;;
 {% endif %}
divide_k:
 {% if k == 1 %}SET LR7 LR10 ; B divided_k ;;
 {% else %}{{ at('LR8',k) }} BLT.S LR10 LR8 divided_k ;;
 DEC LR10 {{ k }} ; INC LR7 1 ; B divide_k ;;{% endif %}
divided_k:
 SET LR8 CR0 ; {{ at('LR10',in0_d1) }}
divide_time:
 BLT.S LR7 LR10 divided_time ;;
 SUB LR7 LR7 LR10 ; INC LR8 1 ; B divide_time ;;
divided_time:
 SET LR12 LR8 ;;
 {% for off in range(0,in0_d0,1) %}ADD LR12 LR12 LR7 ;;{% endfor %}
 SET LR4 CR0 ;;
 {% endif %}
divide_channel:
 BLT.S LR12 LR14 gathered_start ;;
 SUB LR12 LR12 LR14 ; INC LR4 {{ k }} ; B divide_channel ;;
gathered_start:
 SET LR6 CR0 ;;
gather_chunk:
 SET LR0 CR0 ; SET LR1 CR0 ; SET LR5 CR0 ;;
  SET LR2 CR0 ; SET LR3 CR0 ;;
  {% set fused_gather = k * (rows // channels) <= 255 %}
  {{ at('LR7',2*(k-1)) }} BLT.S LR6 LR7 gather_full ;;
  {{ at('LR7',channels-128*(k-1)-(1 if fused_gather else 0)) }} B gather_ready ;;
gather_full:
  {% if fused_gather %}{{ at('LR7',127) }}{% else %}SET LR7 LR15 ;;{% endif %}
gather_ready:
  # The start is already normalized on the first chunk. Later chunks
  # start with the offset left by the preceding chunk's last multiply.
  {{ vec('ADD.FIRST','CR0',iq) }} ; BLT.S LR12 LR14 load_elem ;;
  B gather_wrap ;;
gather_elem:
  ADDBI LRD2 1 ; BLT.S LR12 LR14 load_elem ;;
gather_wrap:
  # The remainder step is smaller than channels, so at most one carry.
  SUB LR12 LR12 LR14 ; INC LR4 {{ k }} ;;
load_elem:
  SET LR13 LR12 ; SET LR10 LR4 {% if k > 1 %}; BLT.S LR12 LR15 low_elem{% endif %} ;;
  {% for i in range(k-1) %}
   {% if not loop.first %}BLT.S LR13 LR15 low_elem ;;{% endif %}
   SUB LR13 LR13 LR15 ; INC LR10 1 ;;
 {% endfor %}
low_elem:
 LD.MULT R0 LR10 {{ cr.in0 }} ;;
   MULT.EE LR13 CR1 0 LR0 {{ full }} {{ iq }} ; ACC.RESHAPE LRD0 LRD2 7 ; INC LR5 1 ; ADD LR12 LR12 LR11 {% if 0 < k * (rows // channels) <= 255 %}; INC LR4 {{ k * (rows // channels) }}{% endif %}{% if k * (rows // channels) <= 255 %} ; BLT.S LR5 LR7 gather_elem{% endif %} ;;
  {% if k * (rows // channels) > 255 %}{% for off in range(0,k * (rows // channels),255) %}INC LR4 {{ [k * (rows // channels) - off,255]|min }} ;;{% endfor %}{% endif %}
  {% if not fused_gather %}BLT.S LR5 LR7 gather_elem ;;{% endif %}
 ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR6 ;;
 LD.MULT R0 LR6 {{ cr.tmp }} ;;
 {{ vec('SUB') }} ; INC LR6 1 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR6 ;;
 INC LR6 1 ; {{ at('LR10',2*k) }}
 BLT.S LR6 LR10 gather_chunk ;;
 {% endif %}
 {% if not tiled %}
 {{ vec('ADD.FIRST','CR0') }} ;;
  {% if k <= 3 %}
  {% for i in range(2*k) %}{{ ld(i) }}
  MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; AGG.SUM{% if loop.first %}.FIRST{% endif %} LR0 {{ full }} ;;
  {% endfor %}
  {% else %}
  SET LR10 CR0 ; LD.MULT R0 LR10 {{ cr.tmp }} ;;
  MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; AGG.SUM.FIRST LR0 {{ full }} ; INC LR10 1 ;;
sum_loop:
  LD.MULT R0 LR10 {{ cr.tmp }} ;;
  MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; AGG.SUM LR0 {{ full }} ; INC LR10 1 ;;
  {{ at('LR7',2*k) }} BLT.S LR10 LR7 sum_loop ;;
  {% endif %}
  {{ average() }}{{ save(51) }}{{ cy(51) }}{{ cy(52,'LR15') }}
 {% for i in range(k) %}
 {{ ld(2*i) }}{{ vec('ADD.FIRST') }} ;; {{ ld(2*i+1) }}{{ vec() }} ;;
 {% for slot in ['LR0','LR15'] %}MULT.RC.VE {{ slot }} CR1 0 LR0 {{ full }} {{ q }} ; ACC.SUB ;;{% endfor %}
 {{ save(24+2*i,2,tail if loop.last else full) }}
 {% endfor %}
 {{ vec('ADD.FIRST','CR0') }} ;;
  {% if k > 3 %}
 {{ at('LR6',24) }}
 MULT.VE LR0 CR0 0 LR0 {{ full }} {{ q }} ; AGG.SUM.FIRST LR0 {{ full }} ;;
 variance_loop:
 LD.MULT.CYCLIC LR6 {{ cr.tmp }} LR0 ;;
 LD.MULT R0 LR6 {{ cr.tmp }} ;;
 MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ q }} ; AGG.SUM LR0 {{ full }} ; INC LR6 1 ;;
 LD.MULT R0 LR6 {{ cr.tmp }} ;;
 MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ q }} ; AGG.SUM LR0 {{ full }} ; LD.MULT.CYCLIC LR6 {{ cr.tmp }} LR15 ;;
 LD.MULT R0 LR6 {{ cr.tmp }} ;;
 MULT.RC.VV LR15 R0 0 LR0 {{ full }} {{ q }} ; AGG.SUM LR0 {{ full }} ; DEC LR6 1 ;;
 LD.MULT R0 LR6 {{ cr.tmp }} ;;
 MULT.RC.VV LR15 R0 0 LR0 {{ full }} {{ q }} ; AGG.SUM LR0 {{ full }} ; INC LR6 2 ;;
 {{ at('LR7',24+2*k) }} BLT.S LR6 LR7 variance_loop ;;
 {% else %}
 {% for i in range(k) %}{% for a in range(2) %}{{ cy(24+2*i+a) }}{% for b in range(2) %}{{ ld(24+2*i+b) }}
 MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ q }} ; AGG.SUM{% if i == 0 and a == 0 and b == 0 %}.FIRST{% endif %} LR0 {{ full }} ;;
 {% endfor %}{% endfor %}{% endfor %}
 {% endif %}
 {{ average() }}{{ ld(56+3*k) }}{{ vec() }} ;;
  {% if true %}
 {{ save(14) }}{{ ld(14) }}{{ vec() }} ;;
 {{ at('LR10',13) }} ACTIVATE.QUANTIZE rsqrt {{ full }} {{ q }} {{ cr.tmp }} LR10 ;;
  {{ cy(13) }}{{ ld(13) }}{{ mac('LR0','ADD.FIRST') }} ;;{{ save(16) }}
 {{ product(14,16) }}{{ save(18) }}
 {{ ld(4,cr.epsilon) }}{{ vec('ADD.FIRST','CR1',iq) }} ;;
 {% for i in range(2) %}{{ ld(18+i) }}{{ vec('SUB') }} ;;{% endfor %}
 {{ save(18) }}
 {% for i in range(2) %}{{ ld(18+i) }}{{ vec('ADD.FIRST' if i == 0 else 'ADD',cr.half) }} ;;{% endfor %}
 {{ save(18) }}{{ cy(13) }}
  {% for i in range(2) %}{{ ld(18+i) }}{{ mac('LR0','ADD.FIRST' if i == 0 else 'ADD') }} ;;{% endfor %}
 {{ ld(13) }}{{ vec() }} ;; {{ save(22) }}
 {% else %}
 {{ at('LR10',13) }} ACTIVATE.QUANTIZE rsqrt {{ full }} {{ q }} {{ cr.tmp }} LR10 ;;
 {{ ld(13) }}{{ vec('ADD.FIRST') }} ;; {{ save(22) }}
 {% endif %}
 {% for i in range(k) %}
 {{ cy(22) }}{{ cy(23,'LR15') }}
  {% for j in range(3) %}{{ ld(i+j*k,cr.gamma) }}{{ mac('LR0','ADD.FIRST' if j == 0 else 'ADD') }} ;;{{ mac('LR15') }} ;;{% endfor %}
 {{ save(8) }}{{ product(24+2*i,8) }}
 {% for j in range(3) %}{{ ld(53+i+j*k) }}{{ vec() }} ;;{% endfor %}
   ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ tail if loop.last else full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR9 ;;
 INC LR9 1 ;;
 {% endfor %}
 {% endif %}
  {% if tiled %}BLT.S LR8 {{cr.qf_gamma}}.H row_loop ;;
 {% else %}BLT.S LR9 {{ cr.M }} row_loop ;;{% endif %}
  HALT ;;
{% endif %}
