{% set packed = n <= 64 %}
{% set aligned = n == 64 and (in1_d2-in0_d1*n)%64 == 0 %}
{% set start = in1_d2-in0_d1*n %}
{% set pitch = (in1_d2+127)//128 %}
{% set chunks = (k+127)//128 %}
{% set direct = aligned %}
{% macro num(reg, value, tmp='LR15') %}
    SET {{reg}} CR0 ;;
    {% for digit in (value|string) %}
    ADD {{reg}} {{reg}} {{reg}} ;;
    SET {{tmp}} {{reg}} ; ADD {{reg}} {{reg}} {{reg}} ;;
    ADD {{reg}} {{reg}} {{reg}} ;;
    ADD {{reg}} {{reg}} {{tmp}} ;;
    {% if digit != '0' %}INC {{reg}} {{digit}} ;;{% endif %}
    {% endfor %}
{% endmacro %}

{# Keep the seed's head setup, aligning each RHS tile once for reuse by
   all queries. A packed pair uses disjoint lanes in its two variants. #}
{% macro align(tag, right) %}
    SET LR8 LR7 ; SET LR10 LR9 ; SET LR14 CR0 ;;
    SET LR15 CR0 ; SET LR12 CR0 ; SET LR13 CR0 ;;
    {% if right %}
    ADDBI LRD14 {{n}} ;;
    MULT.RC.VE LR12 CR0 0 LR12 {{cr.ds}}.L {{cr.qf_in1}}.L ; ACC.ADD.FIRST ;;
    {% endif %}
{{tag}}_load:
    LD.MULT R0 LR8 {{cr.in1}} ;;
{{tag}}_move:
    MULT.EE LR10 CR1 0 LR12 {{cr.ds}}.L {{cr.qf_in1}}.L ; ACC.RESHAPE LRD12 LRD14 7 ;
    DEC LR11 1 ; BEQ LR11 CR1 {{tag}}_store ;;
    INC.MODP2 LR10 CR1 7 ;;
    ADDBI LRD14 1 ; BNE LR10 CR0 {{tag}}_move ;;
    INC LR8 1 ; B {{tag}}_load ;;
{{tag}}_store:
{% endmacro %}

{% if direct and k >= 256 %}
{# Transpose one head into K vectors. Read the strided heads view directly;
   the workspace is reused for the next head after all queries consume it. #}
    SET LR2 LR10 ; SET LR0 CR0 ; SET LR5 CR0 ;;
    SET LR6 CR0 ;;
packed_group:
    SET LR3 {{cr.in0_d1}} ; SET LR11 CR0 ;;
    {% if start%128 %}INC LR11 {{start%128}} ;;{% endif %}
packed_head:
    SET LR7 LR2 ; SET LR12 CR0 ; SET LR13 {{cr.k}} ;;
    INC LR12 128 ;;
transpose_chunk:
    SET LR14 CR0 ; SET LR15 CR0 ; SET LR10 LR13 ;;
    INC LR14 32 ;;
{# Seed the butterfly with four K rows per group. Clamp reads at the
   final source row; the corresponding padded A lanes contribute zero. #}
transpose_seed:
{% for parity in range(2) %}
    SET LR8 LR7 ; SET LR9 CR0 ;;
    {% if parity == 0 %}SET LR10 LR13 ;;{% endif %}
    {% for j in range(4) %}
    LD.MULT.CYCLIC LR8 {{cr.in1}} LR0 ;;
    MULT.RC.VE LR11 CR1 0 LR0 {{cr.ds}}.L {{cr.qf_in1}}.L ; ACC.STRIDE 64 {{'on_inv' if parity else 'on'}} on LR9 ;
    {% if j==3 %}ACTIVATE.QUANTIZE identity {{cr.ds}}.L {{cr.qf_in1}}.L {{cr.rhs}} LR15 ;; INC LR15 1 ;{% else %};; INC LR9 1 ;{% endif %}
    {% if parity or j<3 %}
    DEC LR10 1 ; BLT.S CR1 LR10 seed_advance_{{parity}}_{{j}} ;;
    B seed_done_{{parity}}_{{j}} ;;
seed_advance_{{parity}}_{{j}}:
    ADD LR8 LR8 LR1 ;;
seed_done_{{parity}}_{{j}}:
    {% else %};;{% endif %}
    {% endfor %}
    {% if parity==0 %}SET LR10 LR13 ;;{% endif %}
{% endfor %}
    SET LR7 LR8 ; DEC LR13 4 ; DEC LR14 1 ; BNE LR14 CR1 transpose_seed ;;

{# Each stage moves one channel bit into the row address, and one K
   bit into the lanes. The last stage emits the final K vectors. #}
{% for stage in range(5) %}
{% set stride = 2**(stage+1) %}
{% set src = 64*(stage%2) %}
    SET LR8 CR0 ; SET LR15 CR1 ;;
    INC LR15 1 ; {% if src %}INC LR8 {{src}} ;{% endif %} ;;
    {% if stage==4 %}SET LR9 LR12 ;;{% else %}SET LR9 CR0 ;; {% if not src %}INC LR9 64 ;;{% endif %}{% endif %}
transpose_group_{{stage}}:
    SET LR14 CR0 ; SET LR10 LR8 ;;
    INC LR14 {{stride}} ; INC LR10 {{stride}} ;;
transpose_pair_{{stage}}:
    LD.MULT R0 LR8 {{cr.rhs}} ;;
    {% for parity in range(2) %}
    MULT.VE LR0 CR1 0 LR0 {{cr.ds}}.L {{cr.qf_in1}}.L ; ACC.STRIDE 64 {{'on_inv' if parity else 'on'}} off LR0 ; LD.MULT R0 LR10 {{cr.rhs}} ;;
    MULT.VE LR0 CR1 0 LR0 {{cr.ds}}.L {{cr.qf_in1}}.L ; ACC.STRIDE 64 {{'on_inv' if parity else 'on'}} off LR15 ; ACTIVATE.QUANTIZE identity {{cr.ds}}.L {{cr.qf_in1}}.L {{cr.rhs}} LR9 ;
    {% if not parity %} LD.MULT R0 LR8 {{cr.rhs}} ;; INC LR9 {{stride}} ;;{% else %}INC LR8 1 ; INC LR10 1 ; DEC LR14 1 ;;{% endif %}
    {% endfor %}
    DEC LR9 {{stride-1}} ; BNE LR14 CR0 transpose_pair_{{stage}} ;;
    INC LR8 {{stride}} ; INC LR9 {{stride}} ; SET LR14 CR0 ;;
    INC LR14 {{src+64}} ;;
    BLT.S LR8 LR14 transpose_group_{{stage}} ;;
{% endfor %}
    INC LR12 64 ; BLT.S CR0 LR13 transpose_chunk ;;

    SET LR7 {{cr.m}} ; SET LR14 CR0 ; SET LR15 CR0 ;;
    INC LR14 62 ; INC LR15 128 ;;
{% macro dot_chunk(tag, pair, first) %}
    LD.MULT R0 LR5 {{cr.in0}} ; SET LR10 CR0 ; SET LR12 CR0 ;;
    {% if pair %}LD.MULT R1 LR8 {{cr.in0}} ; INC LR12 63 ;; INC LR8 1 ;;{% endif %}
    LD.MULT.CYCLIC LR9 {{cr.rhs}} LR15 ; DEC LR10 1 ; INC LR5 1 ;;
{{tag}}:
    MULT.RC.VV LR15 R0 0 LR0 {{cr.ds}}.L {{cr.qf_in0}}.L ; AGG.SUM{{'.FIRST' if first else ''}} LR10 {{cr.ds}}.L ; INC LR10 1 ; INC LR9 1 ;
    {% if pair %} ;;
    MULT.RC.VV LR15 R1 0 LR0 {{cr.ds}}.L {{cr.qf_in0}}.L ; AGG.SUM{{'.FIRST' if first else ''}} LR12 {{cr.ds}}.L ; INC LR12 1 ; LD.MULT.CYCLIC LR9 {{cr.rhs}} LR15 ; BLT.S LR10 LR14 {{tag}} ;;
    {% else %} LD.MULT.CYCLIC LR9 {{cr.rhs}} LR15 ; BLT.S LR10 LR14 {{tag}} ;;
    {% endif %}
    MULT.RC.VV LR15 R0 0 LR0 {{cr.ds}}.L {{cr.qf_in0}}.L ; AGG.SUM{{'.FIRST' if first else ''}} LR10 {{cr.ds}}.L ; INC LR10 1 ; INC LR9 1 ;;
    {% if pair %}
    MULT.RC.VV LR15 R1 0 LR0 {{cr.ds}}.L {{cr.qf_in0}}.L ; AGG.SUM{{'.FIRST' if first else ''}} LR12 {{cr.ds}}.L ; INC LR12 1 ;;
    {% endif %}
{% endmacro %}
{% macro query_rows(tag, pair) %}
{{tag}}:
    SET LR9 CR0 ; SET LR13 {{cr.k}} ;;
    INC LR9 128 ;;
    {% if not pair %}DEC LR14 1 ;;{% endif %}
    {% if pair %}{{num('LR8',chunks,'LR10')}} ADD LR8 LR8 LR5 ;;{% endif %}
    {{dot_chunk(tag~'_first',pair,true)}}
{{tag}}_more:
    DEC LR13 128 ;;
    {{dot_chunk(tag~'_add',pair,false)}}
    BLT.S LR15 LR13 {{tag}}_more ;;
    ACTIVATE.QUANTIZE {{act_out0|default('identity')}} {{cr.ds}}.{{'L' if pair else 'H'}} {{cr.qf_out0}}.L {{cr.out0}} LR6 ;;
    INC LR6 1 ; {% if pair %}SET LR5 LR8 ; DEC LR7 2 ;;{% endif %}
{% endmacro %}
    {% if m>1 %}
    {{query_rows('packed_pair',true)}}
    {% if m%2 %}BLT.S CR1 LR7 packed_pair ;;{% else %}BNE LR7 CR0 packed_pair ;;{% endif %}
    {% endif %}
    {% if m%2 %}{{query_rows('packed_tail',false)}};;{% endif %}
    INC LR11 64 ; DEC LR3 1 ;;
    BLT.S LR11 LR15 packed_next ;;
    SET LR11 CR0 ; INC LR2 1 ;;
packed_next:
    BNE LR3 CR0 packed_head ;;
    DEC LR4 1 ; BEQ LR4 CR1 packed_halt ;;
    {{num('LR8',in1_d1*pitch+start//128-in1_d2//128,'LR7')}}
    ADD LR2 LR2 LR8 ; B packed_group ;;
packed_halt:
    HALT ;;
{% elif direct and k >= 4 %}
{# Build the two complementary half-row masks, then stream RHS rows
   one word ahead. The first RHS row stays resident for the short-K path. #}
    SET LR14 LR3 ; SET LR12 CR0 ; SET LR13 CR0 ;;
    MULT.RC.VE LR12 CR0 0 LR12 {{cr.ds}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE identity {{cr.ds}}.L {{cr.qf_in0}}.L {{cr.rhs}} LR14 ;;
    LD.MULT R0 LR14 {{cr.rhs}} ;;
    MULT.EE LR12 {{cr.unit}} 0 LR12 {{cr.ds}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ;;
    SET LR2 LR7 ; SET LR3 LR8 ;;
    MULT.EE LR12 {{cr.mask_byte}} 0 LR12 {{cr.ds}}.L {{cr.qf_in0}}.L ; ACC.RESHAPE LRD12 LRD2 0 ;;
    MULT.EE LR12 {{cr.mask_byte}} 0 LR12 {{cr.ds}}.L {{cr.qf_in0}}.L ; ACC.RESHAPE LRD12 LRD2 0 ; ADDBI LRD2 24 ;;
    ACTIVATE.QUANTIZE identity {{cr.ds}}.L {{cr.tile_ctl}}.H {{cr.rhs}} LR14 ;;
    LD.MASK LR14 {{cr.rhs}} ;;
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR6 CR0 ;;
    SET LR2 LR10 ; SET LR13 LR4 ; {% if chunks == 1 %}DEC LR6 1 ;{% endif %} ;;
fast_group:
    SET LR3 {{cr.in0_d1}} ; SET LR11 CR0 ;;
    {% if start%128 %}INC LR11 {{start%128}} ;;{% endif %}
fast_head:
    SET LR12 LR11 ; SET LR4 {{cr.m}} ; SET LR15 CR0 ;;

{% macro fast_mac(upper, first=false, cached=false) -%}
    MULT.RC.VE {{ ('LR15' if upper else 'LR7') if cached else ('LR12' if upper else 'LR11') }} LR9 {{1 if upper else 0}} LR0 {{cr.ds}}.L {{cr.qf_in0}}.L ; ACC.ADD{{'.FIRST' if first else ''}} ;
{%- endmacro %}
{% macro fast_store(half) -%}
    ACTIVATE.QUANTIZE {{act_out0|default('identity')}} {{cr.ds}}.{{half}} {{cr.qf_out0}}.L {{cr.out0}} LR6 ;
{%- endmacro %}

{% if chunks == 1 %}
    ADD LR14 LR2 LR1 ; INC LR15 128 ; DEC LR12 64 ; LD.MULT R0 LR5 {{cr.in0}} ;;
    ADD LR7 LR11 LR15 ; LD.MULT.CYCLIC LR2 {{cr.in1}} LR15 ;;
    SET LR15 LR7 ; SET LR10 {{cr.k}} ;;
    DEC LR15 64 ; DEC LR10 4 ; SET LR8 LR14 ;;
    {% if m%2 and m>1 %}BEQ LR4 CR1 short_tail ;;{% endif %}
    {% if m>1 %}DEC LR4 {{2 if m%2 else 1}} ;;{% endif %}
{% macro short_row(tag, upper, tail=false) %}
{{tag}}:
    {{fast_mac(upper, not upper, true)}} SET LR9 CR0 ; INC LR5 1 ; {% if not upper %}INC LR6 1 ;{% endif %} LD.MULT.CYCLIC LR14 {{cr.in1}} LR0 ;;
{{tag}}_loop:
    {{fast_mac(upper)}} INC LR9 1 ; ADD LR8 LR8 LR1 ; LD.MULT.CYCLIC LR8 {{cr.in1}} LR0 ; BLT.S LR9 LR10 {{tag}}_loop ;;
    {{fast_mac(upper)}} INC LR9 1 ; ADD LR8 LR8 LR1 ; LD.MULT.CYCLIC LR8 {{cr.in1}} LR0 ; {% if upper %}BEQ LR4 CR1 short_final ;{% endif %} ;;
    {% if tail %}
    {{fast_mac(false)}} INC LR9 1 ; {{fast_store('H')}} ;;
    {% elif upper %}
    {{fast_mac(true)}} INC LR9 1 ; {{fast_store('L')}} DEC LR4 2 ; SET LR8 LR14 ; LD.MULT R0 LR5 {{cr.in0}} ; B short_left ;;
    {% else %}
    {{fast_mac(false)}} INC LR9 1 ; SET LR8 LR14 ; LD.MULT R0 LR5 {{cr.in0}} ;;
    {% endif %}
{% endmacro %}
    {% if m>1 %}
    {{short_row('short_left',false)}}
    {{short_row('short_right',true)}}
    {% endif %}
    {% if m>1 %}
short_final:
    {{fast_mac(true)}} INC LR9 1 ; {{fast_store('L')}} {% if m%2 %}SET LR8 LR14 ; LD.MULT R0 LR5 {{cr.in0}} ;{% endif %} ;;
    {% endif %}
    {% if m%2 %}
    {{short_row('short_tail',false,true)}}
    {% endif %}
{% else %}
    DEC LR12 64 ;;
    {{num('LR15',chunks,'LR7')}}
{% macro long_row(tag, upper, half='') %}
{{tag}}:
    SET LR8 LR2 ; SET LR14 CR0 ;;
    {% if not upper %}MULT.RC.VE LR0 CR0 0 LR0 {{cr.ds}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ;;{% endif %}
{{tag}}_chunk:
    LD.MULT R0 LR5 {{cr.in0}} ; SET LR9 CR0 ; SET LR10 CR0 ;;
    INC LR10 125 ; INC LR14 1 ; INC LR5 1 ; LD.MULT.CYCLIC LR8 {{cr.in1}} LR0 ;;
    BLT.S LR14 LR15 {{tag}}_ready ;;
    SET LR10 CR0 ;;
    {% if (k-1)%128-2 < 0 %}DEC LR10 {{2-(k-1)%128}} ;;{% else %}INC LR10 {{(k-1)%128-2}} ;;{% endif %}
{{tag}}_ready:
    DEC LR9 1 ;;
    {% if k%128 == 1 %}BEQ LR14 LR15 {{tag}}_last ;;{% endif %}
{{tag}}_loop:
    {{fast_mac(upper)}} INC LR9 1 ; ADD LR8 LR8 LR1 ; LD.MULT.CYCLIC LR8 {{cr.in1}} LR0 ; BLT.S LR9 LR10 {{tag}}_loop ;;
{{tag}}_last:
    {{fast_mac(upper)}} INC LR9 1 ; ADD LR8 LR8 LR1 ; BLT.S LR14 LR15 {{tag}}_chunk ;;
    {% if half %}{{fast_store(half)}} ;; INC LR6 1 ;;{% endif %}
{% endmacro %}
long_pair:
    {% if m%2 %}BEQ LR4 CR1 long_tail ;;{% else %}NOP ;;{% endif %}
    {% if m>1 %}
    {{long_row('long_left',false)}}
    {{long_row('long_right',true,'L')}}
    DEC LR4 2 ;;
    BNE LR4 CR0 long_pair ;;
    {% if m%2 %}B fast_finish ;;{% endif %}
    {% endif %}
    {% if m%2 %}{{long_row('long_tail',false,'H')}}{% endif %}
{% endif %}
fast_finish:
    INC LR11 64 ; BEQ LR11 CR0 fast_normal ;;
    SET LR11 CR0 ; INC LR2 1 ;;
fast_normal:
    DEC LR3 1 ; BNE LR3 CR1 fast_head ;;
    BEQ LR13 CR1 fast_halt ;;
    {{num('LR8',in1_d1*pitch+start//128-in1_d2//128,'LR7')}}
    ADD LR2 LR2 LR8 ; DEC LR13 1 ; B fast_group ;;
fast_halt:
    HALT ;;
{% else %}
{% if not direct %}
    {{num('LR2',start//128)}}
    SET LR0 CR0 ;;
rhs_group:
    SET LR4 {{cr.in0_d1}} ; SET LR9 CR0 ;;
    {% if start%128 %}INC LR9 {{start%128}} ;;{% endif %}
rhs_head:
    SET LR7 LR2 ; SET LR5 {{cr.k}} ;;
rhs_k:
    {% if aligned %}
    SET LR12 CR0 ; SET LR14 CR1 ; LD.MULT.CYCLIC LR7 {{cr.in1}} LR12 ;;
    INC LR14 1 ;;
    MULT.RC.VE LR9 CR1 0 LR12 {{cr.ds}}.L {{cr.qf_in1}}.L ; ACC.STRIDE 64 off on LR12 ;;
    ACTIVATE.QUANTIZE identity {{cr.ds}}.H {{cr.qf_in1}}.L {{cr.rhs}} LR0 ;;
    MULT.RC.VE LR12 CR0 0 LR12 {{cr.ds}}.L {{cr.qf_in1}}.L ; ACC.ADD.FIRST ; INC LR0 1 ;;
    MULT.RC.VE LR9 CR1 0 LR12 {{cr.ds}}.L {{cr.qf_in1}}.L ; ACC.STRIDE 64 off on LR14 ;;
    ACTIVATE.QUANTIZE identity {{cr.ds}}.L {{cr.qf_in1}}.L {{cr.rhs}} LR0 ;;
    INC LR0 1 ;;
    {% elif packed %}
    SET LR11 CR0 ;;
    INC LR11 {{n}} ;;
    {{align('left',false)}}
    ACTIVATE.QUANTIZE identity {{cr.ds}}.H {{cr.qf_in1}}.L {{cr.rhs}} LR0 ; SET LR11 CR0 ;;
    INC LR0 1 ; INC LR11 {{n}} ;;
    {{align('right',true)}}
    ACTIVATE.QUANTIZE identity {{cr.ds}}.L {{cr.qf_in1}}.L {{cr.rhs}} LR0 ;;
    INC LR0 1 ;;
    {% else %}
    SET LR6 {{cr.tile_ctl}}.L ;;
rhs_tile:
    SET LR11 CR0 ; BEQ LR6 CR1 rhs_tail_width ;;
    INC LR11 128 ; B rhs_align ;;
rhs_tail_width:
    INC LR11 {{(n-1)%128+1}} ;;
rhs_align:
    {{align('wide',false)}}
    BEQ LR6 CR1 rhs_tail_store ;;
    ACTIVATE.QUANTIZE identity {{cr.ds}}.L {{cr.qf_in1}}.L {{cr.rhs}} LR0 ;;
    INC LR0 1 ; INC LR7 1 ; DEC LR6 1 ; B rhs_tile ;;
rhs_tail_store:
    ACTIVATE.QUANTIZE identity {{cr.ds}}.H {{cr.qf_in1}}.L {{cr.rhs}} LR0 ;;
    INC LR0 1 ;;
    {% for i in range((((n+127)//128-1)+127)//128) %}DEC LR7 {{[128,(n+127)//128-1-128*i]|min}} ;;{% endfor %}
    {% endif %}
    ADD LR7 LR7 LR1 ; DEC LR5 1 ; BNE LR5 CR1 rhs_k ;;
    {{num('LR8',n)}}
    ADD LR9 LR9 LR8 ; SET LR8 CR0 ;;
    INC LR8 128 ;;
rhs_normalize:
    BLT.S LR9 LR8 rhs_advance ;;
    DEC LR9 128 ; INC LR2 1 ; B rhs_normalize ;;
rhs_advance:
    DEC LR4 1 ; BNE LR4 CR1 rhs_head ;;
    BEQ LR0 LR3 compute ;;
    {{num('LR8',in1_d1*pitch + start//128 - (in1_d2//128))}}
    ADD LR2 LR2 LR8 ; B rhs_group ;;
{% endif %}

{% macro reduce(tag, pair, half) %}
{{tag}}:
    SET LR7 LR5 ; SET LR8 {{'LR2' if direct else 'LR11'}} ; SET LR9 {{cr.k}} ;;
    {% if pair %}
    SET LR13 LR7 ;;
    {% for i in range((chunks+127)//128) %}INC LR13 {{[128,chunks-128*i]|min}} ;;{% endfor %}
    {% if direct %}SET LR14 LR11 ;; DEC LR14 64 ;;{% endif %}
    {% endif %}
    MULT.RC.VE LR0 CR0 0 LR0 {{cr.ds}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ;;
{{tag}}_chunk:
    SET LR10 CR0 ; LD.MULT R0 LR7 {{cr.in0}} ;;
    {% if pair %}LD.MULT R1 LR13 {{cr.in0}} ;;{% endif %}
    SET LR12 CR0 ; LD.MULT.CYCLIC LR8 {{cr.in1 if direct else cr.rhs}} LR0 ;;
    INC LR12 127 ; DEC LR10 1 ;;
    {% if direct and pair %}INC LR12 128 ;;{% endif %}
{{tag}}_mac:
    MULT.RC.VE {{'LR11' if direct else 'LR0'}} LR10 0 LR0 {{cr.ds}}.L {{cr.qf_in0}}.L ; ACC.ADD ;
    {% if pair %}
    INC LR10 1 ; {% if not direct %}INC LR8 1 ; LD.MULT.CYCLIC LR8 {{cr.rhs}} LR0 ;{% endif %} ;;
    MULT.RC.VE {{'LR14' if direct else 'LR0'}} LR10 {{1 if direct else 0}} LR0 {{cr.ds}}.L {{cr.qf_in0}}.L ; ACC.ADD ; INC LR10 128 ; {% if direct %}ADD LR8 LR8 LR1 ;{% else %}INC LR8 1 ;{% endif %} DEC LR9 1 ; BEQ LR9 CR1 {{tag}}_end ;;
    {% if direct %}
    DEC LR10 128 ; LD.MULT.CYCLIC LR8 {{cr.in1}} LR0 ; BNE LR10 LR12 {{tag}}_mac ;;
    B {{tag}}_next ;;
    {% else %}DEC LR10 128 ;;{% endif %}
    {% else %}
    INC LR10 1 ; ADD LR8 LR8 LR1 ; DEC LR9 1 ; BEQ LR9 CR1 {{tag}}_end ;;
    {% endif %}
    {% if not (direct and pair) %}
    BEQ LR10 LR12 {{tag}}_next ;;
    LD.MULT.CYCLIC LR8 {{cr.in1 if direct else cr.rhs}} LR0 ; B {{tag}}_mac ;;
    {% endif %}
{{tag}}_next:
    INC LR7 1 ; {% if pair %}INC LR13 1 ;{% endif %} B {{tag}}_chunk ;;
{{tag}}_end:
    ACTIVATE.QUANTIZE {{act_out0|default('identity')}} {{cr.ds}}.{{half}} {{cr.qf_out0}}.L {{cr.out0}} LR6 ;;
{% endmacro %}

compute:
    {% if direct %}
    SET LR14 LR3 ; SET LR12 CR0 ;;
    MULT.RC.VE LR12 CR0 0 LR12 {{cr.ds}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE identity {{cr.ds}}.L {{cr.qf_in0}}.L {{cr.rhs}} LR14 ;;
    LD.MULT R0 LR14 {{cr.rhs}} ;;
    MULT.EE LR12 {{cr.unit}} 0 LR12 {{cr.ds}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ;;
    SET LR13 CR0 ;;
    {{num('LR2',50462976,'LR7')}}
    {{num('LR3',117835012,'LR7')}}
    MULT.EE LR12 {{cr.mask_byte}} 0 LR12 {{cr.ds}}.L {{cr.qf_in0}}.L ; ACC.RESHAPE LRD12 LRD2 0 ;;
    MULT.EE LR12 {{cr.mask_byte}} 0 LR12 {{cr.ds}}.L {{cr.qf_in0}}.L ; ACC.RESHAPE LRD12 LRD2 0 ; ADDBI LRD2 24 ;;
    ACTIVATE.QUANTIZE identity {{cr.ds}}.L {{cr.tile_ctl}}.H {{cr.rhs}} LR14 ;;
    LD.MASK LR14 {{cr.rhs}} ;;
    {% endif %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR5 CR0 ;;
    SET LR6 CR0 ;{% if not direct %} SET LR1 {{'CR1' if packed else cr.tile_ctl ~ '.L'}} ;{% endif %} ;;
    {% if packed and not direct %}INC LR1 1 ;;{% endif %}
    {% if direct %}{{num('LR2',start//128)}}{% endif %}
    {{num('LR15',in0_d0,'LR13')}}
group:
    SET LR3 {{cr.in0_d1}} ;;
    {% if direct %}SET LR11 CR0 ;;{% if start%128 %}INC LR11 {{start%128}} ;;{% endif %}{% endif %}
head:
    SET LR4 {{cr.m}} ;;
row:
    {% if not direct %}SET LR11 LR2 ;;{% elif not m%2 %}NOP ;;{% endif %}
    {% if packed %}
    {% if m%2 %}BEQ LR4 CR1 single ;;{% endif %}
    {% if m>1 %}
    {{reduce('pair',true,'L')}}
    ADD LR5 LR13 CR1 ; DEC LR4 2 ; INC LR6 1 ;;
    BNE LR4 CR0 row ;;
    B head_next ;;
    {% endif %}
    {% if m%2 %}
    {{reduce('single',false,'H')}}
    ADD LR5 LR7 CR1 ; INC LR6 1 ;;
    {% endif %}
    {% else %}
    SET LR14 {{cr.tile_ctl}}.L ;;
tile:
    BEQ LR14 CR1 tail ;;
    {{reduce('full',false,'L')}}
    INC LR6 1 ; INC LR11 1 ; DEC LR14 1 ; B tile ;;
    {{reduce('tail',false,'H')}}
    ADD LR5 LR7 CR1 ; INC LR6 1 ; DEC LR4 1 ; BNE LR4 CR1 row ;;
    {% endif %}
head_next:
    {% if direct %}
    SET LR8 CR0 ; INC LR11 64 ;;
    INC LR8 128 ;;
    BNE LR11 LR8 direct_next ;;
    SET LR11 CR0 ; INC LR2 1 ;;
direct_next:
    DEC LR3 1 ; BNE LR3 CR1 head ;;
    {{num('LR8',in1_d1*pitch+start//128-in1_d2//128,'LR13')}}
    ADD LR2 LR2 LR8 ;;
    {% else %}
    {{num('LR8',k*((n+127)//128)*(2 if packed else 1),'LR13')}}
    ADD LR2 LR2 LR8 ; DEC LR3 1 ; BNE LR3 CR1 head ;;
    {% endif %}
    DEC LR15 1 ; BNE LR15 CR1 group ;;
    HALT ;;
{% endif %}
