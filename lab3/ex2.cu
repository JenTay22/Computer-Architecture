#include <jetson-utils/videoSource.h>
#include <jetson-utils/videoOutput.h>
#define PIXELS 921600

__global__ void rgb2greyKernel(uchar4* image, int width, int height ){
  int indexX = blockIdx.x * blockDim.x + threadIdx.x ;
  int strideX = blockDim.x * gridDim.x ;
  int indexY = blockIdx.y * blockDim.y + threadIdx.y ;
  int strideY = blockDim.y * gridDim.y ;
  for(int i = indexX ; i < PIXELS ; i+= strideX){
    for(int j = indexY ; j < i ; j += strideY){
      int grey = 0.299*image[j].x + 0.587*image[j].y + 0.114*image[j].z ;
      image[j].x = grey ;
      image[j].y  = grey ;
      image[j].z  = grey ;
    }
  }
}

int main( int argc, char** argv ){
  // create input/output streams
  videoSource* input = videoSource::Create(argc, argv, ARG_POSITION(0));
  videoOutput* output = videoOutput::Create(argc, argv, ARG_POSITION(1));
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
    rgb2greyKernel<<<1, 256>>>(image, input->GetWidth(), input->GetHeight());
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
  }
}