#include <jetson-utils/videoSource.h>
#include <jetson-utils/videoOutput.h>

__global__ void rgb2greyKernel(uchar4* image, uchar4* output, int width, int height ){
  int indexX = blockIdx.x * blockDim.x + threadIdx.x ;
  int strideX = blockDim.x * gridDim.x ;
  int pixels = width * height ;
  for(int i = indexX ; i < pixels ; i+= strideX){
    int grey = 0.299*image[i].x + 0.587*image[i].y + 0.114*image[i].z ;
    output[i].x = grey ;
    output[i].y  = grey ;
    output[i].z  = grey ;
  }
}

__global__ void plotHistogramKernel(uchar4* image, hist_t* histogram, int width, int height, int max_freq){
  int index = blockIdx.x * blockDim.x + threadIdx.x;
  uchar4 white_pixel = make_uchar4(255, 255, 255, 255);
  uchar4 black_pixel = make_uchar4(0, 0, 0, 255);
  if (index < 256){
    int freq = histogram[index] * 256 / max_freq;
    for (int i = 0; i < 256; i++){
      int row = height - i - 1;
      if (i <= freq){
        image[row * width + 2*index] = white_pixel;
        image[row * width + 2*index+1] = white_pixel;
      } else {
        image[row * width + 2*index] = black_pixel;
        image[row * width + 2*index+1] = black_pixel;
      }
    }
  }
}

int main( int argc, char** argv ){
  // create input/output streams
  videoSource* input = videoSource::Create(argc, argv, ARG_POSITION(0));
  videoOutput* output = videoOutput::Create(argc, argv, ARG_POSITION(1));
  videoOutput* greyOut = videoOutput::Create("display://0");
  uchar4* outputGrey = NULL ;
  uchar4* greyDevice = NULL ;
  
  if ( !input )
  return 0;
  // capture/display loop
  while (true){
    uchar4* image = NULL; // can be uchar3, uchar4, float3, float4
    int status = 0; // see videoSource::Status
    if ( !input->Capture(&image, 1000, &status) ) {
      if (status == videoSource::TIMEOUT)
        continue;
      break; // EOS
    } 
    int height = input->GetHeight();
    int width = input->GetWidth();
    if(outputGrey == NULL){
      cudaHostAlloc((void**)&outputGrey, width * height * sizeof(uchar4), cudaHostAllocMapped);
      cudaHostGetDevicePointer(greyDevice, outputGrey, 0);
    }
    int blockSize = 256;
    int numBlocks = 48 ;
    rgb2greyKernel<<<numBlocks, blockSize>>>(image, greyDevice, input->GetWidth(), input->GetHeight());
    if ( output != NULL ) {
      output->Render(image, input->GetWidth(), input->GetHeight());
      // Update status bar
      char str[256];
      sprintf(str, "Camera Viewer (%ux%u) | %0.1f FPS", input->GetWidth(),
      input->GetHeight(), output->GetFrameRate());
      output->SetStatus(str);
      if (!output->IsStreaming()) // check if the user quit
        break;
    }
    if ( greyOut != NULL ) {
      greyOut->Render(outputGrey, input->GetWidth(), input->GetHeight());
      // Update status bar
      char str[256];
      sprintf(str, "Camera Viewer Grey (%ux%u) | %0.1f FPS", input->GetWidth(),
      input->GetHeight(), greyOut->GetFrameRate());
      greyOut->SetStatus(str);
      if (!greyOut->IsStreaming()) // check if the user quit
        break;
    }
  }
  cudaHostFree(outputGrey);
}